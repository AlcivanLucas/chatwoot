# Importa sob demanda o histórico de mensagens que a Evolution API já guarda,
# para conversas de caixas "API" ligadas a uma instância da Evolution.
#
# Chamado quando o Chatwoot fica sem mensagens antigas para mostrar (abrir a
# conversa ou rolar até o início): busca na Evolution as mensagens anteriores à
# mais antiga que o Chatwoot já tem para o contato e grava direto no banco
# (insert_all). Sem callbacks: nada é reenviado ao WhatsApp, nem gera
# notificação, webhook, relatório ou lead.
class Evolution::HistoryImporter
  PAGE_SIZE = 100
  TIME_BUDGET = 12 # segundos por importação
  MARGIN = 2.seconds # evita duplicar a mensagem que originou a conversa
  WEBHOOK_PATTERN = %r{\A(?<base>https?://[^/]+(?:/[^?#]*?)?)/chatwoot/webhook/(?<instance>[^/?#]+)}
  SKIP_TYPES = %w[reactionMessage protocolMessage senderKeyDistributionMessage pollUpdateMessage editedMessage
                  albumMessage messageContextInfo ephemeralMessage keepInChatMessage].freeze

  class Error < StandardError; end

  MEDIA_TYPES = %w[imageMessage videoMessage audioMessage stickerMessage documentMessage documentWithCaptionMessage ptvMessage].freeze

  attr_reader :api_key, :base_url, :instance

  def self.for(conversation)
    hook = conversation.account.hooks.enabled.find_by(app_id: 'evolution_history')
    return if hook.blank? || hook.settings.to_h['api_key'].blank?

    channel = conversation.inbox.channel
    return unless channel.is_a?(Channel::Api)

    match = channel.webhook_url.to_s.match(WEBHOOK_PATTERN)
    return unless match

    new(conversation, hook.settings['api_key'], match[:base], match[:instance])
  end

  def initialize(conversation, api_key, base_url, instance)
    @conversation = conversation
    @contact = conversation.contact
    @api_key = api_key
    @base_url = base_url
    @instance = instance
  end

  # Grava até `needed` mensagens anteriores à mais antiga conhecida. Devolve
  # quantas foram gravadas.
  def import!(needed: 20)
    return 0 if exhausted? || remote_jids.empty?

    @deadline = Time.current + TIME_BUDGET
    threshold = oldest_known_at - MARGIN
    records = remote_jids.flat_map { |jid| older_records(jid, threshold, needed) }
                         .uniq { |r| r.dig('key', 'id') }
                         .sort_by { |r| -r['messageTimestamp'].to_i }
                         .first(needed)
    rows = build_rows(records)
    return 0 if rows.empty?

    Message.insert_all(rows) # rubocop:disable Rails/SkipsModelValidations
    enqueue_media(rows)
    rows.size
  end

  # Ainda há histórico na Evolution para buscar nas próximas rolagens?
  def more_history?
    !exhausted?
  end

  # Baixa as mídias em segundo plano; o texto aparece na hora com um indicador.
  def enqueue_media(rows)
    media_ids = rows.filter_map { |r| r[:source_id] if r[:content_attributes]['wa_media'] }
    return if media_ids.empty?

    ids = Message.where(conversation_id: @conversation.id, source_id: media_ids).pluck(:id)
    Evolution::HistoryMediaJob.perform_later(@conversation.id, ids) if ids.any?
  end

  def download_media(wa_id)
    uri = URI.parse("#{@base_url}/chat/getBase64FromMediaMessage/#{@instance}")
    request = Net::HTTP::Post.new(uri)
    request['apikey'] = @api_key
    request['Content-Type'] = 'application/json'
    request.body = { message: { key: { id: wa_id } }, convertToMp4: false }.to_json
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 5, read_timeout: 60) do |http|
      http.request(request)
    end
    raise Error, "Evolution respondeu #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    raise Error, e.message
  end

  private

  def remote_jids
    @remote_jids ||= begin
      jids = []
      jids << @contact.identifier if @contact.identifier.to_s.include?('@')
      digits = @contact.phone_number.to_s.gsub(/\D/, '')
      jids << "#{digits}@s.whatsapp.net" if digits.length >= 10
      jids.uniq!
      # O WhatsApp passou a identificar contatos por "@lid": a Evolution guarda as
      # mensagens nesse JID e informa o número em key.remoteJidAlt.
      (jids + jids.filter_map { |jid| lid_for(jid) if jid.end_with?('@s.whatsapp.net') }).uniq
    end
  end

  def lid_for(phone_jid)
    Rails.cache.fetch(['evolution_lid', @instance, phone_jid], expires_in: 7.days) do
      record = find_messages({ key: { remoteJidAlt: phone_jid } }, 1, 1).first
      jid = record&.dig('key', 'remoteJid').to_s
      jid.end_with?('@lid') ? jid : ''
    end.presence
  rescue Error
    nil
  end

  # A mensagem mais antiga do contato nesta caixa, em qualquer conversa: assim a
  # importação não repete o que já está em conversas anteriores.
  def oldest_known_at
    Message.where(inbox_id: @conversation.inbox_id, conversation_id: contact_conversation_ids).minimum(:created_at) || Time.current
  end

  def contact_conversation_ids
    @conversation.inbox.conversations.where(contact_id: @contact.id).select(:id)
  end

  # A Evolution ignora filtro por data e devolve do mais novo para o mais antigo:
  # percorre as páginas a partir de onde parou na última vez (cursor em cache).
  def older_records(jid, threshold, needed)
    found = []
    page = Rails.cache.read(cursor_key(jid)) || 1
    while found.size < needed && Time.current < @deadline
      records = fetch_page(jid, page)
      if records.empty?
        Rails.cache.write(exhausted_key(jid), true, expires_in: 6.hours)
        break
      end
      found.concat(records.select { |r| r['messageTimestamp'].to_i < threshold.to_i && content_for(r).present? })
      page += 1 if found.size < needed
    end
    Rails.cache.write(cursor_key(jid), page, expires_in: 7.days)
    found
  end

  def exhausted?
    remote_jids.all? { |jid| Rails.cache.read(exhausted_key(jid)) }
  end

  def cursor_key(jid) = ['evolution_history_cursor', @conversation.id, jid]
  def exhausted_key(jid) = ['evolution_history_done', @conversation.id, jid]

  def fetch_page(jid, page)
    find_messages({ key: { remoteJid: jid } }, page, PAGE_SIZE)
  end

  def find_messages(where, page, offset)
    uri = URI.parse("#{@base_url}/chat/findMessages/#{@instance}")
    request = Net::HTTP::Post.new(uri)
    request['apikey'] = @api_key
    request['Content-Type'] = 'application/json'
    request.body = { where: where, page: page, offset: offset }.to_json
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 5, read_timeout: 8) do |http|
      http.request(request)
    end
    raise Error, "Evolution respondeu #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    Array(JSON.parse(response.body).dig('messages', 'records'))
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
    raise Error, e.message
  end

  def build_rows(records)
    existing = Message.where(conversation_id: @conversation.id, source_id: records.map { |r| "WAID:#{r.dig('key', 'id')}" })
                      .pluck(:source_id).to_set
    records.filter_map do |record|
      source_id = "WAID:#{record.dig('key', 'id')}"
      next if existing.include?(source_id)

      content = content_for(record)
      next if content.blank?

      row(record, source_id, content)
    end
  end

  def content_for(record)
    Evolution::HistoryContent.text(record, group: @contact.identifier.to_s.end_with?('@g.us'))
  end

  def row(record, source_id, content)
    from_me = record.dig('key', 'fromMe') == true
    created_at = Time.zone.at(record['messageTimestamp'].to_i)
    {
      account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, conversation_id: @conversation.id,
      message_type: from_me ? 1 : 0, status: from_me ? 1 : 0, content_type: 0, private: false,
      content: content, processed_message_content: content, source_id: source_id,
      sender_type: from_me ? nil : 'Contact', sender_id: from_me ? nil : @contact.id,
      content_attributes: { 'imported_from' => 'whatsapp_history', 'wa_media' => MEDIA_TYPES.include?(record['messageType']) || nil }.compact,
      created_at: created_at, updated_at: created_at
    }
  end
end
