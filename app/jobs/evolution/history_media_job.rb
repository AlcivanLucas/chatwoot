# Baixa da Evolution as mídias das mensagens importadas do histórico e anexa às
# mensagens. Atualiza a tela pelo ActionCable diretamente (sem dispatcher), para
# não disparar webhooks de volta à Evolution.
class Evolution::HistoryMediaJob < ApplicationJob
  queue_as :low

  MAX_BYTES = 20.megabytes
  MEDIA_PREFIXES = Evolution::HistoryContent::MEDIA_LABELS.values.uniq + ['📎 Arquivo']
  UNAVAILABLE = '(mídia não disponível: o WhatsApp não guarda mais este arquivo)'

  def perform(conversation_id, message_ids)
    conversation = Conversation.find_by(id: conversation_id)
    importer = conversation && Evolution::HistoryImporter.for(conversation)
    return unless importer

    Message.where(id: message_ids, conversation_id: conversation_id).includes(:attachments).find_each do |message|
      attach(importer, message)
    rescue Evolution::HistoryImporter::Error, ActiveRecord::RecordInvalid, ArgumentError => e
      Rails.logger.warn("[evolution_history] mídia da mensagem #{message.id}: #{e.message}")
      mark_unavailable(message)
    end
  end

  # O WhatsApp só guarda as mídias por algumas semanas: as antigas não podem mais
  # ser baixadas. Deixa isso claro no indicador, mantendo a legenda.
  def mark_unavailable(message)
    content = message.content.to_s
    return if content.include?(UNAVAILABLE)

    marked = content.lines.map { |line| line.start_with?(*MEDIA_PREFIXES) ? "#{line.chomp} #{UNAVAILABLE}\n" : line }.join.strip
    return if marked == content

    message.update_columns(content: marked, processed_message_content: marked) # rubocop:disable Rails/SkipsModelValidations
    ActionCableListener.instance.message_updated(Events::Base.new(Events::Types::MESSAGE_UPDATED, Time.zone.now, message: message.reload))
  end

  private

  def attach(importer, message)
    return if message.attachments.any?

    data = importer.download_media(message.source_id.to_s.delete_prefix('WAID:'))
    bytes = Base64.decode64(data['base64'].to_s)
    return if bytes.empty? || bytes.bytesize > MAX_BYTES

    mimetype = data['mimetype'].to_s.split(';').first.presence || 'application/octet-stream'
    message.attachments.create!(
      account_id: message.account_id, file_type: file_type(mimetype),
      file: { io: StringIO.new(bytes), filename: filename(data, mimetype), content_type: mimetype }
    )
    # Remove o indicador ("📷 Imagem") e mantém só a legenda, se houver.
    caption = message.content.to_s.lines.reject { |line| line.start_with?(*MEDIA_PREFIXES) }.join.strip.presence
    message.update_columns(content: caption, processed_message_content: caption) # rubocop:disable Rails/SkipsModelValidations
    ActionCableListener.instance.message_updated(Events::Base.new(Events::Types::MESSAGE_UPDATED, Time.zone.now, message: message.reload))
  end

  def file_type(mimetype)
    case mimetype
    when %r{\Aimage/} then :image
    when %r{\Aaudio/} then :audio
    when %r{\Avideo/} then :video
    else :file
    end
  end

  def filename(data, mimetype)
    return data['fileName'] if data['fileName'].present?

    ext = Rack::Mime::MIME_TYPES.invert[mimetype]&.delete_prefix('.') || mimetype.split('/').last
    "whatsapp.#{ext}"
  end
end
