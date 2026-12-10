# Cliente da API de integração do ViaLog (rotas /api/integracoes/crm/*).
# O token identifica a transportadora no ViaLog; aqui ele só é repassado.
# user_id/conversation_id identificam quem está agindo (rotas de edição).
class Integrations::Vialog::Client
  class Error < StandardError
    attr_reader :status, :code, :campos

    def initialize(message, status: nil, code: nil, campos: nil)
      super(message)
      @status = status
      @code = code
      @campos = campos
    end
  end

  TIMEOUT = 5
  WRITE_TIMEOUT = 30
  BASE_PATH = '/api/integracoes/crm'.freeze

  def initialize(hook, user_id: nil, conversation_id: nil)
    @url = hook.settings.to_h['url'].to_s.strip.chomp('/')
    @token = hook.settings.to_h['token'].to_s.strip
    @user_id = user_id
    @conversation_id = conversation_id
  end

  def status
    get('/status')
  end

  def encomendas(telefone, pagina: 1)
    get('/encomendas', telefone: telefone, pagina: pagina)
  end

  # O telefone é de um cliente cadastrado na transportadora? (regras de entrada de leads)
  def cliente?(telefone)
    get('/cliente', telefone: telefone)['cliente'] == true
  end

  def get(path, query = {})
    perform(Net::HTTP::Get, path, query: query)
  end

  def post(path, body)
    perform(Net::HTTP::Post, path, body: body)
  end

  def patch(path, body)
    perform(Net::HTTP::Patch, path, body: body)
  end

  # file: ActionDispatch::Http::UploadedFile
  def upload(path, file)
    perform(Net::HTTP::Post, path, file: file)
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

  def perform(verb, path, query: {}, body: nil, file: nil)
    uri = build_uri(path, query)
    request = build_request(verb, uri, body, file)
    timeout = verb == Net::HTTP::Get ? TIMEOUT : WRITE_TIMEOUT
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: TIMEOUT,
                                                   read_timeout: timeout, write_timeout: timeout) do |http|
      http.request(request)
    end
    handle(response)
  rescue URI::InvalidURIError
    raise Error, 'URL inválida'
  rescue Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError, EOFError
    raise Error, 'ViaLog indisponível'
  end

  def build_uri(path, query)
    uri = URI.parse("#{@url}#{BASE_PATH}#{path}")
    raise Error, 'URL inválida' unless %w[http https].include?(uri.scheme) && uri.host.present?

    uri.query = URI.encode_www_form(query) if query.present?
    uri
  end

  def build_request(verb, uri, body, file)
    request = verb.new(uri)
    request['Authorization'] = "Bearer #{@token}"
    request['Accept'] = 'application/json'
    request['User-Agent'] = 'CRM-Integration/1.0'
    request['X-CRM-User-Id'] = @user_id.to_s if @user_id
    request['X-CRM-Conversation-Id'] = @conversation_id.to_s if @conversation_id
    if file
      options = { filename: file.original_filename, content_type: file.content_type }
      request.set_form([['file', file.tempfile, options]], 'multipart/form-data')
    elsif body
      request['Content-Type'] = 'application/json'
      request.body = body.to_json
    end
    request
  end

  def handle(response)
    body = parse(response.body)
    return body if response.is_a?(Net::HTTPSuccess)

    raise Error.new(error_message(response, body), status: response.code.to_i, code: body['code'], campos: body['campos'])
  end

  def parse(raw)
    JSON.parse(raw.to_s)
  rescue JSON::ParserError
    {}
  end

  def error_message(response, body)
    # Sem `code` (rotas antigas) ou NAO_AUTORIZADO, é o token da integração; com
    # outro `code`, o problema é do usuário e a mensagem do ViaLog vale.
    token_error = body['code'] == 'NAO_AUTORIZADO' || (body['code'].blank? && %w[401 403].include?(response.code))
    return 'token inválido ou integração desativada no ViaLog' if token_error

    body['error'].presence || "ViaLog respondeu #{response.code}"
  end
end
