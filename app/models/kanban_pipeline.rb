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
# Indexes
#
#  index_kanban_pipelines_on_account_id  (account_id)
#
class KanbanPipeline < ApplicationRecord
  include KanbanPositionable

  DEFAULT_NAME = 'Pipeline de Vendas'.freeze
  # [nome, cor, tipo, fila do SDR (D67)]
  DEFAULT_STAGES = [['Novo', '#1f93ff', :open, true], ['Qualificando', '#f5b800', :open, true],
                    ['Proposta enviada', '#8b5cf6', :open, false], ['Negociação', '#f97316', :open, false],
                    ['Ganho', '#10b981', :won, false], ['Perdido', '#ef4444', :lost, false]].freeze

  belongs_to :account
  # leads antes das etapas: lead depende da etapa.
  has_many :leads, foreign_key: :pipeline_id, dependent: :destroy, inverse_of: :pipeline
  has_many :stages, -> { order(:position, :id) }, class_name: 'KanbanStage', foreign_key: :pipeline_id,
                                                  dependent: :destroy, inverse_of: :pipeline
  has_many :inbox_routes, through: :stages

  validates :name, presence: true

  def self.create_with_stages!(account, name)
    transaction do
      pipeline = account.kanban_pipelines.create!(name: name, position: account.kanban_pipelines.count)
      DEFAULT_STAGES.each_with_index do |(stage_name, color, kind, qualification), i|
        pipeline.stages.create!(account: account, name: stage_name, color: color, kind: kind, qualification: qualification,
                                position: i)
      end
      pipeline
    end
  end

  # D60: a caixa de entrada define o funil e a etapa de entrada; sem rota, 1º funil e 1ª etapa.
  def self.entry_stage_for(inbox)
    route = KanbanInboxRoute.find_by(inbox_id: inbox.id)
    route ? route.stage : ensure_default!(inbox.account).stages.first
  end

  # D60: troca as caixas que alimentam este funil. Caixa que estava em outro funil vem para este.
  def replace_inbox_routes!(routes)
    stage_ids = stages.ids
    transaction do
      KanbanInboxRoute.where(stage_id: stage_ids).destroy_all
      routes.each do |route|
        stage_id = route[:stage_id].to_i
        raise ActiveRecord::RecordNotFound unless stage_ids.include?(stage_id)

        inbox = account.inboxes.find(route[:inbox_id])
        KanbanInboxRoute.find_or_initialize_by(inbox_id: inbox.id).update!(account: account, stage_id: stage_id)
      end
    end
  end

  # Conta sem funil ganha o padrão (primeiro acesso ao Kanban ou primeiro lead automático).
  def self.ensure_default!(account)
    account.kanban_pipelines.first || create_with_stages!(account, DEFAULT_NAME)
  end
end
