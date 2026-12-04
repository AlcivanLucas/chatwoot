require 'rails_helper'

RSpec.describe 'Leads close/qualify and funnel settings API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:pipeline) { KanbanPipeline.create_with_stages!(account, 'Vendas') }
  let(:stages) { pipeline.stages.index_by(&:name) }
  let(:lead) { Lead.create!(account: account, stage: stages['Qualificando'], contact: create(:contact, account: account), title: 'Frete') }

  describe 'POST /api/v1/accounts/{account.id}/leads/:id/close' do
    let(:url) { "/api/v1/accounts/#{account.id}/leads/#{lead.id}/close" }

    it 'closes the lead as lost with the reason' do
      post url, params: { result: 'lost', lost_reason: 'Preço' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body).to include('stage_id' => stages['Perdido'].id, 'lost_reason' => 'Preço')
    end

    it 'requires a reason to close as lost' do
      post url, params: { result: 'lost' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(lead.reload.stage_id).to eq(stages['Qualificando'].id)
    end

    it 'rejects an unknown result' do
      post url, params: { result: 'maybe' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/leads/:id/qualify' do
    it 'moves the lead out of the qualification stages' do
      post "/api/v1/accounts/#{account.id}/leads/#{lead.id}/qualify", headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['stage_id']).to eq(stages['Proposta enviada'].id)
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/leads?open=1' do
    it 'lists only open leads' do
      closed = Lead.create!(account: account, stage: stages['Ganho'], contact: lead.contact, title: 'Antigo')

      get "/api/v1/accounts/#{account.id}/leads", params: { contact_id: lead.contact_id, open: 1 },
                                                  headers: agent.create_new_auth_token

      expect(response.parsed_body['payload'].pluck('id')).to eq([lead.id])
      expect(closed).to be_persisted
    end
  end

  describe 'PUT /api/v1/accounts/{account.id}/kanban_pipelines/:id/inbox_routes' do
    let(:inbox) { create(:inbox, account: account) }
    let(:url) { "/api/v1/accounts/#{account.id}/kanban_pipelines/#{pipeline.id}/inbox_routes" }

    it 'is forbidden for agents' do
      put url, params: { routes: [{ inbox_id: inbox.id, stage_id: stages['Novo'].id }] }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:forbidden)
    end

    it 'moves the inbox from another pipeline to this one' do
      other = KanbanPipeline.create_with_stages!(account, 'Suporte')
      KanbanInboxRoute.create!(account: account, inbox: inbox, stage: other.stages.first)

      put url, params: { routes: [{ inbox_id: inbox.id, stage_id: stages['Qualificando'].id }] },
               headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['inbox_routes']).to eq([{ 'inbox_id' => inbox.id, 'stage_id' => stages['Qualificando'].id }])
      expect(KanbanInboxRoute.where(inbox_id: inbox.id).pluck(:stage_id)).to eq([stages['Qualificando'].id])
    end

    it 'rejects a stage of another pipeline' do
      other = KanbanPipeline.create_with_stages!(account, 'Suporte')

      put url, params: { routes: [{ inbox_id: inbox.id, stage_id: other.stages.first.id }] },
               headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
      expect(KanbanInboxRoute.count).to eq(0)
    end
  end

  describe 'PATCH /api/v1/accounts/{account.id}/kanban_pipelines/:id/stages/:stage_id' do
    let(:stage) { stages['Proposta enviada'] }
    let(:url) { "/api/v1/accounts/#{account.id}/kanban_pipelines/#{pipeline.id}/stages/#{stage.id}" }

    it 'saves the qualification flag and the automations, and clears them with an empty list' do
      actions = [{ action_name: 'send_message', action_params: ['Olá!'] }]
      patch url, params: { stage: { qualification: true, on_enter_actions: actions } }, headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body).to include('qualification' => true,
                                              'on_enter_actions' => [{ 'action_name' => 'send_message', 'action_params' => ['Olá!'] }])

      patch url, params: { stage: { on_enter_actions: [] } }, headers: admin.create_new_auth_token, as: :json
      expect(stage.reload.on_enter_actions).to eq([])
    end

    it 'rejects unknown actions' do
      patch url, params: { stage: { on_enter_actions: [{ action_name: 'delete_everything', action_params: ['x'] }] } },
                 headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
