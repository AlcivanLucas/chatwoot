class Kanban::StageAutomationJob < ApplicationJob
  queue_as :medium

  def perform(lead_id, stage_id)
    lead = Lead.find_by(id: lead_id)
    stage = KanbanStage.find_by(id: stage_id)
    return if lead.nil? || stage.nil?

    Kanban::StageAutomationService.new(lead: lead, stage: stage).perform
  end
end
