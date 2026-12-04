class Api::V1::Accounts::KanbanPipelinesController < Api::V1::Accounts::BaseController
  LEADS_PER_STAGE = 100

  # D6: todos veem; criar/editar/reordenar/apagar funil só administrador.
  before_action :require_admin, except: [:index, :board]
  before_action :fetch_pipeline, only: [:update, :destroy, :board, :inbox_routes]

  def index
    KanbanPipeline.ensure_default!(Current.account)
    pipelines = Current.account.kanban_pipelines.includes(stages: :inbox_routes).to_a
    counts = Current.account.leads.group(:pipeline_id).count
    values = Current.account.leads.group(:pipeline_id).sum(:value)
    payload = pipelines.map { |p| pipeline_json(p).merge(leads_count: counts[p.id].to_i, total_value: values[p.id].to_d.to_s) }
    render json: { payload: payload }
  end

  def create
    pipeline = KanbanPipeline.create_with_stages!(Current.account, pipeline_params[:name])
    render json: pipeline_json(pipeline)
  end

  def update
    @pipeline.update!(pipeline_params)
    render json: pipeline_json(@pipeline)
  end

  def destroy
    if Current.account.kanban_pipelines.count <= 1
      return render json: { error: 'Não é possível apagar o último funil' }, status: :unprocessable_entity
    end

    @pipeline.destroy!
    head :ok
  end

  def reorder
    Current.account.kanban_pipelines.reorder_by_ids!(params[:ids])
    head :ok
  end

  # D60: { routes: [{ inbox_id, stage_id }] } substitui as caixas que alimentam este funil.
  def inbox_routes
    routes = params.permit(routes: [:inbox_id, :stage_id]).fetch(:routes, [])
    @pipeline.replace_inbox_routes!(routes)
    render json: pipeline_json(@pipeline.reload)
  end

  def board
    scope = filtered_leads
    totals = scope.group(:stage_id).count
    values = scope.group(:stage_id).sum(:value)
    stages = @pipeline.stages.to_a
    leads = stages.to_h { |s| [s.id, scope.where(stage_id: s.id).order(:position, :id).limit(LEADS_PER_STAGE).to_a] }
    cards = LeadCardsBuilder.new(leads.values.flatten).perform.group_by { |c| c[:stage_id] }

    render json: {
      pipeline: { id: @pipeline.id, name: @pipeline.name },
      stages: stages.map do |s|
        stage_json(s).merge(total: totals[s.id].to_i, value: values[s.id].to_d.to_s, leads: cards[s.id] || [])
      end
    }
  end

  private

  def require_admin
    head :forbidden unless Current.account_user&.administrator?
  end

  def fetch_pipeline
    @pipeline = Current.account.kanban_pipelines.find(params[:id])
  end

  def pipeline_params
    params.require(:pipeline).permit(:name)
  end

  def filtered_leads
    scope = @pipeline.leads
    scope = scope.where(assignee_id: params[:assignee_id]) if params[:assignee_id].present?
    scope = scope.joins(:conversation).where(conversations: { inbox_id: params[:inbox_id] }) if params[:inbox_id].present?
    scope = scope.tagged_with(params[:label], on: :labels) if params[:label].present?
    if params[:q].present?
      scope = scope.left_joins(:contact)
                   .where('leads.title ILIKE :q OR contacts.name ILIKE :q', q: "%#{Lead.sanitize_sql_like(params[:q])}%")
    end
    scope
  end

  def pipeline_json(pipeline)
    routes = pipeline.stages.flat_map(&:inbox_routes).map { |r| { inbox_id: r.inbox_id, stage_id: r.stage_id } }
    { id: pipeline.id, name: pipeline.name, position: pipeline.position, stages: pipeline.stages.map { |s| stage_json(s) },
      inbox_routes: routes }
  end

  def stage_json(stage)
    { id: stage.id, name: stage.name, color: stage.color, position: stage.position, kind: stage.kind,
      qualification: stage.qualification, on_enter_actions: stage.on_enter_actions }
  end
end
