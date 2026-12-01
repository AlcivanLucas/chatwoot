class Api::V1::Accounts::KanbanStagesController < Api::V1::Accounts::BaseController
  before_action :require_admin
  before_action :fetch_stage, only: [:update, :destroy]

  def create
    stage = Current.account.kanban_stages.create!(stage_params.reverse_merge(position: Current.account.kanban_stages.count))
    render json: stage
  end

  def update
    @stage.update!(stage_params)
    render json: @stage
  end

  def destroy
    @stage.destroy!
    head :ok
  end

  private

  def require_admin
    head :forbidden unless Current.account_user.administrator?
  end

  def fetch_stage
    @stage = Current.account.kanban_stages.find(params[:id])
  end

  def stage_params
    params.require(:kanban_stage).permit(:name, :color, :position)
  end
end
