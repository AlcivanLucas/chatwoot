# == Schema Information
#
# Table name: kanban_stages
#
#  id          :bigint           not null, primary key
#  color       :string           default("#1f93ff"), not null
#  kind        :integer          default("open"), not null
#  name        :string           not null
#  position    :integer          default(0), not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  account_id  :bigint           not null
#  pipeline_id :bigint           not null
#
class KanbanStage < ApplicationRecord
  include KanbanPositionable

  belongs_to :account
  belongs_to :pipeline, class_name: 'KanbanPipeline', inverse_of: :stages
  has_many :leads, foreign_key: :stage_id, dependent: :destroy, inverse_of: :stage

  enum :kind, { open: 0, won: 1, lost: 2 }, validate: true

  validates :name, presence: true

  after_update :sync_leads_closed_at, if: :saved_change_to_kind?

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

  # D7: trocar o tipo da etapa atualiza closed_at dos leads dela.
  def sync_leads_closed_at
    leads.update_all(closed_at: open? ? nil : Arel.sql('COALESCE(closed_at, NOW())'))
  end
end
