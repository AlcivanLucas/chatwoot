# Converte um registro de mensagem da Evolution (formato Baileys) em texto para
# o histórico do Chatwoot. Mídias viram um indicador com a legenda, se houver.
module Evolution::HistoryContent
  MEDIA_LABELS = {
    'imageMessage' => '📷 Imagem', 'videoMessage' => '🎥 Vídeo', 'audioMessage' => '🎤 Áudio',
    'stickerMessage' => '🗒️ Figurinha', 'documentMessage' => '📄 Documento', 'ptvMessage' => '🎥 Vídeo'
  }.freeze

  module_function

  def text(record, group: false)
    message = record['message'] || {}
    type = record['messageType'].to_s
    return if Evolution::HistoryImporter::SKIP_TYPES.include?(type)

    body = body_for(type, message)
    return if body.blank?

    sender = record['pushName'].presence
    group && sender && record.dig('key', 'fromMe') != true ? "**#{sender}:**\n#{body}" : body
  end

  def body_for(type, message)
    case type
    when 'conversation' then message['conversation']
    when 'extendedTextMessage' then message.dig('extendedTextMessage', 'text')
    when 'documentWithCaptionMessage' then media('documentMessage', message.dig('documentWithCaptionMessage', 'message', 'documentMessage'))
    when *MEDIA_LABELS.keys then media(type, message[type])
    when 'locationMessage', 'liveLocationMessage' then location(message[type])
    when 'contactMessage' then "👤 Contato: #{message.dig('contactMessage', 'displayName')}"
    when 'contactsArrayMessage' then '👤 Contatos'
    when 'buttonsResponseMessage' then message.dig('buttonsResponseMessage', 'selectedDisplayText')
    when 'listResponseMessage' then message.dig('listResponseMessage', 'title')
    when 'templateButtonReplyMessage' then message.dig('templateButtonReplyMessage', 'selectedDisplayText')
    else message['conversation'] || message.dig('extendedTextMessage', 'text')
    end
  end

  def media(type, data)
    data ||= {}
    label = MEDIA_LABELS.fetch(type, '📎 Arquivo')
    label = "#{label}: #{data['fileName']}" if type == 'documentMessage' && data['fileName'].present?
    [label, data['caption'].presence].compact.join("\n")
  end

  def location(data)
    data ||= {}
    lat = data['degreesLatitude']
    lng = data['degreesLongitude']
    lat && lng ? "📍 Localização: https://maps.google.com/?q=#{lat},#{lng}" : '📍 Localização'
  end
end
