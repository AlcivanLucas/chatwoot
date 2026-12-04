# Encomendas do ViaLog para o contato de uma conversa. Só responde com o app
# ViaLog ativado na conta (senão 404), e só para conversas que o usuário vê.
class Api::V1::Accounts::Integrations::VialogController < Api::V1::Accounts::Integrations::BaseController
  before_action :fetch_hook

  def encomendas
    telefone = contact_phone
    return render json: { itens: [], total: 0, pagina: 1, porPagina: 20 } if telefone.blank?

    pagina = params[:pagina].to_i.clamp(1, 50)
    data = Rails.cache.fetch(['vialog_encomendas', Current.account.id, telefone, pagina], expires_in: 60.seconds) do
      Integrations::Vialog::Client.new(@hook).encomendas(telefone, pagina: pagina)
    end
    render json: data
  rescue Integrations::Vialog::Client::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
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

  # Telefone do contato; sem ele, o número do JID do WhatsApp. Grupos não têm encomendas.
  def contact_phone
    contact = conversation.contact
    return contact.phone_number if contact.phone_number.present?

    identifier = contact.identifier.to_s
    return if identifier.end_with?('@g.us')

    identifier.split('@').first if identifier.include?('@s.whatsapp.net')
  end
end
