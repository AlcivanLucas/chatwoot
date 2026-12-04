# == Schema Information
#
# Table name: kanban_inbox_routes
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#  inbox_id   :bigint           not null
#  stage_id   :bigint           not null
#
# Indexes
#
#  index_kanban_inbox_routes_on_account_id  (account_id)
#  index_kanban_inbox_routes_on_inbox_id    (inbox_id) UNIQUE
#  index_kanban_inbox_routes_on_stage_id    (stage_id)
#
# D60: conversas de uma caixa de entrada viram leads neste funil, nesta etapa de entrada.
class KanbanInboxRoute < ApplicationRecord
  belongs_to :account
  belongs_to :inbox
  belongs_to :stage, class_name: 'KanbanStage', inverse_of: :inbox_routes

  validates :inbox_id, uniqueness: true
  validate :records_belong_to_account

  private

  def records_belong_to_account
    errors.add(:inbox_id, :invalid) if inbox && inbox.account_id != account_id
    errors.add(:stage_id, :invalid) if stage && stage.account_id != account_id
  end
end
