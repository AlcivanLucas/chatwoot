# Tela do SDR (docs/sdr-automacoes-plano.md, D67–D69). Todos os usuários da conta veem (D6).
class Api::V1::Accounts::SdrController < Api::V1::Accounts::BaseController
  QUEUE_LIMIT = 200
  PERIOD_DAYS = [1, 7, 30].freeze

  # GET /sdr/queue?pipeline_id=&assignee=me|unassigned|all|<user_id>
  # Quem espera resposta há mais tempo primeiro; depois os leads mais antigos.
  def queue
    scope = filter_assignee(queue_scope)
    leads = scope.left_joins(:conversation)
                 .reorder(Conversation.arel_table[:waiting_since].asc.nulls_last, Lead.arel_table[:created_at].asc)
                 .limit(QUEUE_LIMIT).to_a
    ActiveRecord::Associations::Preloader.new(records: leads, associations: [:stage]).call
    cards = LeadCardsBuilder.new(leads).perform
    payload = leads.zip(cards).map { |lead, card| card.merge(queue_fields(lead)) }
    render json: { payload: payload, meta: { count: scope.count } }
  end

  # GET /sdr/metrics?pipeline_id=&days=1|7|30 (1 = hoje)
  def metrics
    columns = metric_counts
    response_times = first_response_times
    render json: {
      period: { days: period_days, since: period_start.to_i },
      totals: metrics_row(columns.transform_values { |counts| counts.values.sum }, response_times.values.flatten),
      agents: agents_rows(columns, response_times)
    }
  end

  private

  # { métrica => { responsável => quantidade } }
  def metric_counts
    {
      received: created_leads.group(:assignee_id).count,
      qualified: stage_events.qualified.group(:owner_id).count,
      disqualified: stage_events.disqualified.group(:owner_id).count,
      in_queue: queue_scope.group(:assignee_id).count
    }
  end

  def queue_scope
    scope = Current.account.leads.joins(:stage).where(kanban_stages: { kind: KanbanStage.kinds[:open], qualification: true })
    params[:pipeline_id].present? ? scope.where(pipeline_id: params[:pipeline_id]) : scope
  end

  def filter_assignee(scope)
    case params[:assignee].to_s
    when 'all' then scope
    when 'unassigned' then scope.where(assignee_id: nil)
    when /\A\d+\z/ then scope.where(assignee_id: params[:assignee])
    else scope.where(assignee_id: Current.user.id)
    end
  end

  def queue_fields(lead)
    {
      stage: { id: lead.stage.id, name: lead.stage.name, color: lead.stage.color },
      waiting_since: lead.conversation&.waiting_since&.to_i
    }
  end

  def period_days
    days = params[:days].to_i
    PERIOD_DAYS.include?(days) ? days : 7
  end

  def period_start
    @period_start ||= period_days == 1 ? Time.zone.now.beginning_of_day : period_days.days.ago
  end

  def created_leads
    scope = Current.account.leads.where(created_at: period_start..)
    params[:pipeline_id].present? ? scope.where(pipeline_id: params[:pipeline_id]) : scope
  end

  def stage_events
    scope = Current.account.lead_events.where(created_at: period_start..)
    params[:pipeline_id].present? ? scope.joins(:lead).where(leads: { pipeline_id: params[:pipeline_id] }) : scope
  end

  # Segundos até a 1ª resposta, por responsável da conversa, das conversas dos leads do período.
  def first_response_times
    Current.account.conversations
           .where(id: created_leads.select(:conversation_id), created_at: period_start..)
           .where.not(first_reply_created_at: nil)
           .pluck(:assignee_id, :created_at, :first_reply_created_at)
           .group_by(&:first)
           .transform_values { |rows| rows.map { |_, created_at, replied_at| replied_at - created_at } }
  end

  def agents_rows(columns, response_times)
    ids = (columns.values.flat_map(&:keys) + response_times.keys).uniq
    users = Current.account.users.where(id: ids.compact).index_by(&:id)
    ids.map do |id|
      counts = columns.transform_values { |by_agent| by_agent[id].to_i }
      user = users[id]
      metrics_row(counts, response_times[id] || []).merge(
        agent: user && { id: user.id, name: user.name, thumbnail: user.avatar_url }
      )
    end
  end

  def metrics_row(counts, response_seconds)
    decided = counts[:qualified] + counts[:disqualified]
    counts.merge(
      qualification_rate: decided.zero? ? nil : (counts[:qualified].to_f / decided).round(4),
      avg_first_response_seconds: response_seconds.empty? ? nil : (response_seconds.sum / response_seconds.size).round
    )
  end
end
