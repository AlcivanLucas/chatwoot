# Regras de entrada de leads com o ViaLog (Kanban). Só administradores.
class Api::V1::Accounts::LeadRoutingRulesController < Api::V1::Accounts::BaseController
  before_action :require_admin
  before_action :fetch_rule, only: [:update, :destroy]

  def index
    rules = Current.account.lead_routing_rules.order(:position, :id)
    render json: { payload: rules.map { |r| rule_json(r) },
                   vialog_enabled: Current.account.hooks.enabled.exists?(app_id: 'vialog') }
  end

  def create
    rules = Current.account.lead_routing_rules
    rule = rules.create!(rule_params.merge(position: (rules.maximum(:position) || -1) + 1))
    render json: rule_json(rule)
  end

  def update
    @rule.update!(rule_params)
    render json: rule_json(@rule)
  end

  def destroy
    @rule.destroy!
    head :ok
  end

  def reorder
    Current.account.lead_routing_rules.reorder_by_ids!(params[:ids])
    head :ok
  end

  private

  def require_admin
    head :forbidden unless Current.account_user&.administrator?
  end

  def fetch_rule
    @rule = Current.account.lead_routing_rules.find(params[:id])
  end

  def rule_params
    params.require(:rule).permit(:stage_id, :inbox_id, :vialog_customer)
  end

  def rule_json(rule)
    rule.slice(:id, :stage_id, :inbox_id, :vialog_customer, :position)
  end
end
