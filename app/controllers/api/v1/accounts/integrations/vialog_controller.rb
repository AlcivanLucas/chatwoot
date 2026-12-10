# Encomendas do ViaLog para o contato de uma conversa. Só responde com o app
# ViaLog ativado na conta (senão 404), e só para conversas que o usuário vê.
# A edição é repassada ao ViaLog em nome do usuário logado, e apenas para
# encomendas do telefone do contato da conversa.
class Api::V1::Accounts::Integrations::VialogController < Api::V1::Accounts::Integrations::BaseController
  MAX_PAGES = 50
  # Só estes campos têm o novo valor escrito na nota; os demais (dados pessoais,
  # texto livre, anexos, ids) aparecem apenas pelo nome.
  NOTE_VALUE_FIELDS = %w[
    statusEntrega statusPagamento formaPagamento dataPagamento valorFrete valorMercadoria
    volumes tipoEmbalagem tipoFrete redespacho linhaId cidadeOrigemId cidadeId
  ].freeze
  # Status HTTP do ViaLog repassados. O 401 nunca é: o painel deslogaria o usuário.
  FORWARDED_STATUSES = [403, 404, 409, 413, 422, 429].freeze

  before_action :fetch_hook
  before_action :conversation
  before_action :ensure_contact_shipment, only: [:show, :update, :update_status, :attach, :history]

  rescue_from Integrations::Vialog::Client::Error, with: :render_vialog_error

  def encomendas
    telefone = contact_phone
    return render json: { itens: [], total: 0, pagina: 1, porPagina: 20 } if telefone.blank?

    render json: list_page(telefone, params[:pagina].to_i.clamp(1, MAX_PAGES))
  end

  def vinculo
    render json: client.get("/vinculos/#{Current.user.id}")
  end

  def vincular
    render json: client.post('/vinculos', crmUserId: Current.user.id.to_s, nome: Current.user.name, email: Current.user.email)
  end

  def opcoes
    render json: client.get('/opcoes')
  end

  def viagens
    render json: client.get('/viagens', linhaId: params[:linhaId].to_s)
  end

  def clientes
    render json: client.get('/clientes', q: params[:q].to_s)
  end

  def ctes
    render json: client.get('/ctes', q: params[:q].to_s)
  end

  def show
    render json: client.get(shipment_path)
  end

  def update
    save(shipment_path, %w[dados atualizadoEm confirmarConferencia])
  end

  def update_status
    save("#{shipment_path}/status", %w[statusEntrega statusPagamento formaPagamento dataPagamento anexos atualizadoEm])
  end

  def attach
    file = params[:file]
    return head :unprocessable_entity unless file.respond_to?(:tempfile)

    render json: client.upload("#{shipment_path}/anexos", file)
  end

  def history
    render json: client.get("#{shipment_path}/historico")
  end

  private

  def fetch_hook
    @hook = Current.account.hooks.enabled.find_by(app_id: 'vialog')
    head :not_found unless @hook
  end

  def conversation
    @conversation ||= Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account)
                                                            .perform.find_by!(display_id: params[:conversation_id])
  end

  def contact_phone
    Integrations::Vialog::Client.phone_for(conversation.contact)
  end

  def client
    Integrations::Vialog::Client.new(@hook, user_id: Current.user.id, conversation_id: conversation.display_id)
  end

  def codigo
    params[:codigo].to_i
  end

  def shipment_path
    "/encomendas/#{codigo}"
  end

  def cache_key(telefone, pagina)
    ['vialog_encomendas', Current.account.id, telefone, pagina]
  end

  def list_page(telefone, pagina, force: false)
    Rails.cache.fetch(cache_key(telefone, pagina), expires_in: 60.seconds, force: force) do
      Integrations::Vialog::Client.new(@hook).encomendas(telefone, pagina: pagina)
    end
  end

  # O código tem que estar na lista do telefone do contato. Se o cache não o
  # tiver, consulta de novo sem cache antes de recusar.
  def ensure_contact_shipment
    telefone = contact_phone
    return if telefone.present? && (listed?(telefone, force: false) || listed?(telefone, force: true))

    render json: { error: 'Encomenda não pertence ao contato desta conversa', code: 'FORA_DO_ESCOPO' }, status: :forbidden
  end

  def listed?(telefone, force:)
    (1..MAX_PAGES).each do |pagina|
      data = list_page(telefone, pagina, force: force)
      itens = Array(data['itens'])
      return true if itens.any? { |item| item['codigo'].to_i == codigo }
      break if itens.empty? || pagina * data['porPagina'].to_i >= data['total'].to_i
    end
    false
  end

  def save(path, keys)
    data = client.patch(path, request.request_parameters.slice(*keys))
    telefone = contact_phone
    (1..MAX_PAGES).each { |pagina| Rails.cache.delete(cache_key(telefone, pagina)) }
    create_note(data['alteracoes'])
    render json: data
  end

  # A encomenda já foi salva no ViaLog: falha na nota não pode virar erro.
  def create_note(alteracoes)
    return if alteracoes.blank?

    changes = alteracoes.map do |change|
      next "#{change['label']} atualizado" unless NOTE_VALUE_FIELDS.include?(change['campo'])

      "#{change['label']} → #{change['depois']}"
    end
    content = "📦 Encomenda ##{codigo} editada por #{Current.user.name}: #{changes.join('; ')}"
    Messages::MessageBuilder.new(Current.user, conversation, { content: content, private: true }).perform
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: Current.account).capture_exception
  end

  def render_vialog_error(error)
    status = FORWARDED_STATUSES.include?(error.status) ? error.status : 422
    render json: { error: error.message, code: error.code, campos: error.campos }.compact, status: status
  end
end
