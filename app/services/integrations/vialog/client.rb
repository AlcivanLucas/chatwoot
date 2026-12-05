# Cliente da API de integração do ViaLog (rotas /api/integracoes/crm/*).
# O token identifica a transportadora no ViaLog; aqui ele só é repassado.
class Integrations::Vialog::Client
  class Error < StandardError; end

  TIMEOUT = 5

  def initialize(hook)
    @url = hook.settings.to_h['url'].to_s.strip.chomp('/')
    @token = hook.settings.to_h['token'].to_s.strip
  end

  def status
    get('/api/integracoes/crm/status')
  end

  def encomendas(telefone, pagina: 1)
    get('/api/integracoes/crm/encomendas', telefone: telefone, pagina: pagina)
  end

  # O telefone é de um cliente cadastrado na transportadora? (regras de entrada de leads)
  def cliente?(telefone)
    get('/api/integracoes/crm/cliente', telefone: telefone)['cliente'] == true
  end

  # Telefone do contato; sem ele, o número do JID do WhatsApp. Grupos não têm.
  def self.phone_for(contact)
    return if contact.nil?
    return contact.phone_number if contact.phone_number.present?

    identifier = contact.identifier.to_s
    return if identifier.end_with?('@g.us')

    identifier.split('@').first if identifier.include?('@s.whatsapp.net')
  end

  private

  def get(path, query = {})
    uri = URI.parse("#{@url}#{path}")
    raise Error, 'URL inválida' unless %w[http https].include?(uri.scheme) && uri.host.present?

    uri.query = URI.encode_www_form(query) if query.present?
    request = Net::HTTP::Get.new(uri)
    request['Authorization'] = "Bearer #{@token}"
    request['Accept'] = 'application/json'
    request['User-Agent'] = 'CRM-Integration/1.0'
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.request(request)
    end
    body = parse(response.body)
    raise Error, error_message(response, body) unless response.is_a?(Net::HTTPSuccess)

    body
  rescue URI::InvalidURIError
    raise Error, 'URL inválida'
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError, EOFError
    raise Error, 'ViaLog indisponível'
  end

  def parse(raw)
    JSON.parse(raw.to_s)
  rescue JSON::ParserError
    {}
  end

  def error_message(response, body)
    return 'token inválido ou integração desativada no ViaLog' if %w[401 403].include?(response.code)

    body['error'].presence || "ViaLog respondeu #{response.code}"
  end
end
