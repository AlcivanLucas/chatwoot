# == Schema Information
#
# Table name: kanban_stages
#
#  id               :bigint           not null, primary key
#  color            :string           default("#1f93ff"), not null
#  kind             :integer          default("open"), not null
#  name             :string           not null
#  on_enter_actions :jsonb            not null
#  position         :integer          default(0), not null
#  qualification    :boolean          default(FALSE), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  account_id       :bigint           not null
#  pipeline_id      :bigint           not null
#
# Indexes
#
#  index_kanban_stages_on_account_id   (account_id)
#  index_kanban_stages_on_pipeline_id  (pipeline_id)
#
class KanbanStage < ApplicationRecord
  include KanbanPositionable

  # D65: ações que rodam quando um lead entra na etapa (Kanban::StageAutomationService).
  ACTION_NAMES = %w[send_message add_private_note assign_agent assign_team round_robin_team add_label
                    due_in_days send_webhook_event].freeze

  belongs_to :account
  belongs_to :pipeline, class_name: 'KanbanPipeline', inverse_of: :stages
  has_many :leads, foreign_key: :stage_id, dependent: :destroy, inverse_of: :stage
  has_many :inbox_routes, class_name: 'KanbanInboxRoute', foreign_key: :stage_id, dependent: :destroy, inverse_of: :stage
  has_many :routing_rules, class_name: 'LeadRoutingRule', foreign_key: :stage_id, dependent: :delete_all, inverse_of: :stage

  enum :kind, { open: 0, won: 1, lost: 2 }, validate: true

  validates :name, presence: true
  validate :on_enter_actions_shape

  after_update :sync_leads_closed_at, if: :saved_change_to_kind?

  # Chaves sempre como string, igual ao que volta do jsonb.
  def on_enter_actions=(actions)
    super(Array(actions).map { |action| action.to_h.deep_stringify_keys })
  end

  # Leads da etapa vão para a primeira outra etapa do funil antes de apagar.
  def destroy_moving_leads!
    target = pipeline.stages.where.not(id: id).first
    return false unless target

    transaction do
      leads.update_all(stage_id: target.id, closed_at: target.open? ? nil : Arel.sql('COALESCE(closed_at, NOW())'))
      leads.reset
      destroy!
    end
  end

  private

  def on_enter_actions_shape
    return if on_enter_actions.is_a?(Array) && on_enter_actions.all? { |action| valid_action?(action) }

    errors.add(:on_enter_actions, :invalid)
  end

  def valid_action?(action)
    action.is_a?(Hash) && ACTION_NAMES.include?(action['action_name']) &&
      action['action_params'].is_a?(Array) && action['action_params'].any?(&:present?)
  end

  # D7: trocar o tipo da etapa atualiza closed_at dos leads dela.
  def sync_leads_closed_at
    leads.update_all(closed_at: open? ? nil : Arel.sql('COALESCE(closed_at, NOW())'))
  end
end
