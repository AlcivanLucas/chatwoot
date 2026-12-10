class Api::V1::Accounts::AgentsController < Api::V1::Accounts::BaseController
  before_action :fetch_agent, except: [:create, :index, :bulk_create]
  before_action :check_authorization

  def index
    @agents = agents
  end

  def create
    builder = AgentBuilder.new(
      email: new_agent_params['email'],
      name: new_agent_params['name'],
      role: new_agent_params['role'],
      availability: new_agent_params['availability'],
      auto_offline: new_agent_params['auto_offline'],
      inviter: current_user,
      account: Current.account
    )

    @agent = builder.perform
  rescue AgentBuilder::LimitExceededError => e
    render_payment_required(e.message)
  end

  def update
    @agent.update!(agent_params.slice(:name).compact)
    @agent.current_account_user.update!(agent_params.slice(*account_user_attributes).compact)
  end

  def destroy
    @agent.current_account_user.destroy!
    delete_user_record(@agent)
    head :ok
  end

  # Link para o agente criar a propria senha (o mesmo do e-mail de convite),
  # exibido ao administrador para copiar quando nao ha SMTP configurado.
  def invite_link
    # Logo apos o cadastro, com SMTP o convite ja foi por e-mail: nao gera outro
    # token (invalidaria o link do e-mail).
    return render json: { email_sent: true } if params[:after_create].present? && ENV['SMTP_ADDRESS'].present?

    error = invite_link_error
    return render json: { error: error }, status: :unprocessable_entity if error

    base = ENV.fetch('FRONTEND_URL', root_url).chomp('/')
    url = "#{base}/app/auth/password/edit?#{{ reset_password_token: @agent.send(:set_reset_password_token) }.to_query}"
    render json: { url: url, expires_in_hours: (Devise.reset_password_within / 1.hour).to_i }
  end

  def bulk_create
    emails = params[:emails]

    bulk_create_agents(emails)
    # This endpoint is used to bulk create agents during onboarding
    # onboarding_step key in present in Current account custom attributes, since this is a one time operation
    clear_onboarding_step
    head :ok
  rescue AgentBuilder::LimitExceededError => e
    render_payment_required(e.message)
  end

  private

  def check_authorization
    super(User)
  end

  # Convite pendente: sempre. Usuario ja verificado: so agente (nao admin) que
  # esta apenas nesta conta, para um admin nao assumir o acesso de outro admin
  # nem de quem participa de outras contas.
  def invite_link_error
    return 'Use "Esqueceu a senha" para a sua propria conta.' if @agent.id == current_user.id
    return 'Não é possível gerar link para um super admin.' if @agent.is_a?(SuperAdmin)
    return unless @agent.confirmed?
    return 'Administradores verificados devem usar "Esqueceu a senha".' if @agent.current_account_user&.administrator?
    return if @agent.account_users.count == 1

    'Este usuário já está verificado e participa de outras contas; ele deve usar "Esqueceu a senha".'
  end

  def fetch_agent
    @agent = agents.find(params[:id])
  end

  def account_user_attributes
    [:role, :availability, :auto_offline]
  end

  def allowed_agent_params
    [:name, :email, :role, :availability, :auto_offline]
  end

  def agent_params
    params.require(:agent).permit(allowed_agent_params)
  end

  def new_agent_params
    params.require(:agent).permit(:email, :name, :role, :availability, :auto_offline)
  end

  def agents
    @agents ||= Current.account.users.order_by_full_name.includes(:account_users, { avatar_attachment: [:blob] })
  end

  def bulk_create_agents(emails)
    email_limit_error = nil

    Current.account.with_lock do
      raise AgentBuilder::LimitExceededError if emails.count > available_agent_count

      emails.each do |email|
        create_agent_from_email(email)
      rescue CustomExceptions::Account::EmailLimitExceeded => e
        email_limit_error = e
      end
    end

    raise email_limit_error if email_limit_error
  end

  def create_agent_from_email(email)
    builder = AgentBuilder.new(
      email: email,
      name: email.split('@').first,
      inviter: current_user,
      account: Current.account
    )
    builder.perform
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.info "[Agent#bulk_create] ignoring email #{email}, errors: #{e.record.errors}"
  end

  def clear_onboarding_step
    Current.account.custom_attributes.delete('onboarding_step')
    Current.account.save!
  end

  def available_agent_count
    Current.account.usage_limits[:agents] - Current.account.account_users.count
  end

  def delete_user_record(agent)
    DeleteObjectJob.perform_later(agent) if agent.reload.account_users.blank?
  end
end

Api::V1::Accounts::AgentsController.prepend_mod_with('Api::V1::Accounts::AgentsController')
