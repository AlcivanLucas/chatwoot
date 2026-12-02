# == Schema Information
#
# Table name: kanban_pipelines
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  position   :integer          default(0), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#
class KanbanPipeline < ApplicationRecord
  include KanbanPositionable

  DEFAULT_NAME = 'Pipeline de Vendas'.freeze
  DEFAULT_STAGES = [['Novo', '#1f93ff', :open], ['Qualificando', '#f5b800', :open], ['Proposta enviada', '#8b5cf6', :open],
                    ['Negociação', '#f97316', :open], ['Ganho', '#10b981', :won], ['Perdido', '#ef4444', :lost]].freeze

  belongs_to :account
  # leads antes das etapas: lead depende da etapa.
  has_many :leads, foreign_key: :pipeline_id, dependent: :destroy, inverse_of: :pipeline
  has_many :stages, -> { order(:position, :id) }, class_name: 'KanbanStage', foreign_key: :pipeline_id,
                                                  dependent: :destroy, inverse_of: :pipeline

  validates :name, presence: true

  def self.create_with_stages!(account, name)
    transaction do
      pipeline = account.kanban_pipelines.create!(name: name, position: account.kanban_pipelines.count)
      DEFAULT_STAGES.each_with_index do |(stage_name, color, kind), i|
        pipeline.stages.create!(account: account, name: stage_name, color: color, kind: kind, position: i)
      end
      pipeline
    end
  end

  # Conta sem funil ganha o padrão (primeiro acesso ao Kanban ou primeiro lead automático).
  def self.ensure_default!(account)
    account.kanban_pipelines.first || create_with_stages!(account, DEFAULT_NAME)
  end
end
