# == Schema Information
#
# Table name: kanban_stages
#
#  id         :bigint           not null, primary key
#  color      :string           default("#1f93ff"), not null
#  name       :string           not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#
class KanbanStage < ApplicationRecord
  DEFAULTS = [['Novo', '#1f93ff'], ['Qualificando', '#f5b800'], ['Proposta enviada', '#8b5cf6'],
              ['Negociação', '#f97316'], ['Ganho', '#10b981'], ['Perdido', '#ef4444']].freeze

  belongs_to :account
  has_many :conversations, dependent: :nullify

  validates :name, presence: true

  default_scope { order(:position, :id) }

  def self.seed_defaults(account)
    DEFAULTS.each_with_index { |(name, color), i| account.kanban_stages.create!(name: name, color: color, position: i) }
  end
end
