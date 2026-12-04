class Api::V1::Accounts::KanbanPipelines::StagesController < Api::V1::Accounts::BaseController
  # D6: gestão de etapas só administrador.
  before_action :require_admin
  before_action :fetch_pipeline
  before_action :fetch_stage, only: [:update, :destroy]

  def create
    stage = @pipeline.stages.create!(stage_params.merge(account: Current.account, position: @pipeline.stages.count))
    render json: stage_json(stage)
  end

  def update
    @stage.update!(stage_params)
    render json: stage_json(@stage)
  end

  # Leads vão para a primeira outra etapa; a última etapa não pode ser apagada.
  def destroy
    return head :ok if @stage.destroy_moving_leads!

    render json: { error: 'Não é possível apagar a última etapa' }, status: :unprocessable_entity
  end

  def reorder
    @pipeline.stages.reorder_by_ids!(params[:ids])
    head :ok
  end

  private

  def require_admin
    head :forbidden unless Current.account_user&.administrator?
  end

  def fetch_pipeline
    @pipeline = Current.account.kanban_pipelines.find(params[:kanban_pipeline_id])
  end

  def fetch_stage
    @stage = @pipeline.stages.find(params[:id])
  end

  def stage_params
    permitted = params.require(:stage).permit(:name, :color, :kind, :qualification,
                                              on_enter_actions: [:action_name, { action_params: [] }])
    # Lista vazia não passa no permit de lista de objetos; vazia = etapa sem automações.
    permitted[:on_enter_actions] ||= [] if params[:stage].key?(:on_enter_actions)
    permitted
  end

  def stage_json(stage)
    { id: stage.id, name: stage.name, color: stage.color, position: stage.position, kind: stage.kind,
      qualification: stage.qualification, on_enter_actions: stage.on_enter_actions }
  end
end
