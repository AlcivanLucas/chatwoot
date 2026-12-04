require 'rails_helper'

RSpec.describe 'SDR API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:pipeline) { KanbanPipeline.create_with_stages!(account, 'Vendas') }
  let(:stages) { pipeline.stages.index_by(&:name) }

  def create_lead(stage_name, assignee: nil, conversation: nil)
    contact = conversation&.contact || create(:contact, account: account)
    Lead.create!(account: account, stage: stages[stage_name], contact: contact, conversation: conversation,
                 assignee: assignee, title: contact.name)
  end

  describe 'GET /api/v1/accounts/{account.id}/sdr/queue' do
    it 'returns unauthorized for anonymous users' do
      get "/api/v1/accounts/#{account.id}/sdr/queue"

      expect(response).to have_http_status(:unauthorized)
    end

    it 'lists my open leads in qualification stages, longest waiting first' do
      # A conversa grava waiting_since ao ser criada; ajusta depois.
      recent = create(:conversation, account: account).tap { |c| c.update!(waiting_since: 5.minutes.ago) }
      oldest = create(:conversation, account: account).tap { |c| c.update!(waiting_since: 2.hours.ago) }
      waiting_recent = create_lead('Novo', assignee: agent, conversation: recent)
      waiting_oldest = create_lead('Qualificando', assignee: agent, conversation: oldest)
      create_lead('Proposta enviada', assignee: agent)
      create_lead('Novo', assignee: other_agent)

      get "/api/v1/accounts/#{account.id}/sdr/queue", headers: agent.create_new_auth_token, as: :json

      body = response.parsed_body
      expect(body['payload'].pluck('id')).to eq([waiting_oldest.id, waiting_recent.id])
      expect(body['payload'].first['stage']['name']).to eq('Qualificando')
      expect(body['payload'].first['waiting_since']).to eq(oldest.waiting_since.to_i)
      expect(body['meta']['count']).to eq(2)
    end

    it 'filters unassigned and all leads' do
      unassigned = create_lead('Novo')
      mine = create_lead('Novo', assignee: agent)

      get "/api/v1/accounts/#{account.id}/sdr/queue", params: { assignee: 'unassigned' }, headers: agent.create_new_auth_token
      expect(response.parsed_body['payload'].pluck('id')).to eq([unassigned.id])

      get "/api/v1/accounts/#{account.id}/sdr/queue", params: { assignee: 'all' }, headers: agent.create_new_auth_token
      expect(response.parsed_body['payload'].pluck('id')).to contain_exactly(unassigned.id, mine.id)
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/sdr/metrics' do
    it 'counts received, qualified and disqualified leads per owner' do
      qualified = create_lead('Novo', assignee: agent)
      disqualified = create_lead('Qualificando', assignee: agent)
      create_lead('Novo', assignee: other_agent)
      qualified.update!(stage: stages['Proposta enviada'], assignee: other_agent)
      disqualified.close!('lost', lost_reason: 'Sem interesse')

      get "/api/v1/accounts/#{account.id}/sdr/metrics", params: { days: 7 }, headers: agent.create_new_auth_token

      body = response.parsed_body
      expect(body['totals']).to include('received' => 3, 'qualified' => 1, 'disqualified' => 1, 'qualification_rate' => 0.5,
                                        'in_queue' => 1)
      agent_row = body['agents'].find { |row| row.dig('agent', 'id') == agent.id }
      expect(agent_row).to include('qualified' => 1, 'disqualified' => 1, 'in_queue' => 0)
    end

    it 'averages the first response time of the conversations of new leads' do
      conversation = create(:conversation, account: account, assignee: agent)
      conversation.update!(first_reply_created_at: conversation.created_at + 90.seconds)
      create_lead('Novo', assignee: agent, conversation: conversation)

      get "/api/v1/accounts/#{account.id}/sdr/metrics", params: { days: 1 }, headers: agent.create_new_auth_token

      expect(response.parsed_body['totals']['avg_first_response_seconds']).to eq(90)
    end
  end
end
