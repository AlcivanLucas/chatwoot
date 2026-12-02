# D6: todos os usuários da conta veem, criam e movem leads (CRM compartilhado).
class Api::V1::Accounts::LeadsController < Api::V1::Accounts::BaseController
  before_action :fetch_lead, only: [:show, :update, :destroy, :move]

  def index
    scope = Current.account.leads
    scope = scope.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    scope = scope.where(customer_id: params[:customer_id]) if params[:customer_id].present?
    scope = scope.where(conversation_id: find_conversation(params[:conversation_id]).id) if params[:conversation_id].present?
    render json: { payload: LeadCardsBuilder.new(scope.order(created_at: :desc).limit(100)).perform }
  end

  def show
    render_card
  end

  def create
    @lead = Current.account.leads.new
    apply_params
    # D10: sem conversa informada, vincula a mais recente do contato.
    @lead.conversation ||= @lead.contact&.conversations&.order(last_activity_at: :desc)&.first
    @lead.stage ||= pipeline_for_create.stages.first
    @lead.title = @lead.contact&.name if @lead.title.blank?
    @lead.save!
    render_card
  end

  def update
    apply_params
    @lead.save!
    render_card
  end

  def destroy
    @lead.destroy!
    head :ok
  end

  def move
    @lead.move_to!(Current.account.kanban_stages.find(params[:stage_id]), params[:position])
    render_card
  end

  private

  def fetch_lead
    @lead = Current.account.leads.find(params[:id])
  end

  def lead_params
    params.require(:lead).permit(:title, :pipeline_id, :stage_id, :contact_id, :conversation_id, :assignee_id, :value,
                                 :priority, :due_on, labels: [])
  end

  # IDs vêm do cliente: tudo é resolvido dentro da conta atual.
  def apply_params
    p = lead_params
    @lead.assign_attributes(p.slice(:title, :value, :priority, :due_on))
    @lead.stage = Current.account.kanban_stages.find(p[:stage_id]) if p[:stage_id].present?
    @lead.contact = Current.account.contacts.find(p[:contact_id]) if p[:contact_id].present?
    @lead.assignee = p[:assignee_id].present? ? Current.account.users.find(p[:assignee_id]) : nil if p.key?(:assignee_id)
    @lead.conversation = p[:conversation_id].present? ? find_conversation(p[:conversation_id]) : nil if p.key?(:conversation_id)
    @lead.contact ||= @lead.conversation&.contact
    @lead.label_list = p[:labels] if p.key?(:labels)
  end

  def pipeline_for_create
    return KanbanPipeline.ensure_default!(Current.account) if lead_params[:pipeline_id].blank?

    Current.account.kanban_pipelines.find(lead_params[:pipeline_id])
  end

  # conversation_id do contrato é o display_id.
  def find_conversation(display_id)
    Current.account.conversations.find_by!(display_id: display_id)
  end

  def render_card
    render json: LeadCardsBuilder.new([@lead]).perform.first
  end
end
