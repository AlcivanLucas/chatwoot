require 'rails_helper'

RSpec.describe 'ViaLog Integration API', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, phone_number: '+5588999990000') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/integrations/vialog" }
  let(:crm_url) { 'https://vialog.test/api/integracoes/crm' }
  let(:params) { { conversation_id: conversation.display_id } }

  def create_hook
    allow_any_instance_of(Integrations::Vialog::Client).to receive(:status).and_return({}) # rubocop:disable RSpec/AnyInstance
    create(:integrations_hook, account: account, app_id: 'vialog', settings: { url: 'https://vialog.test', token: 'secret' })
  end

  def stub_list(codigos, pagina: 1, total: codigos.size)
    body = { itens: codigos.map { |codigo| { codigo: codigo } }, total: total, pagina: pagina, porPagina: 20 }
    stub_request(:get, "#{crm_url}/encomendas").with(query: hash_including('pagina' => pagina.to_s))
                                               .to_return(status: 200, body: body.to_json)
  end

  before { create(:inbox_member, user: agent, inbox: inbox) }

  it 'returns not found when the integration is disabled' do
    get "#{base_url}/encomendas/10", params: params, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:not_found)
  end

  context 'with the integration enabled' do
    before { create_hook }

    it 'rejects a conversation the user cannot access' do
      outsider = create(:user, account: account, role: :agent)

      get "#{base_url}/encomendas/10", params: params, headers: outsider.create_new_auth_token

      expect(response).to have_http_status(:not_found)
      expect(a_request(:any, /vialog\.test/)).not_to have_been_made
    end

    it 'rejects a code that is not in the contact list' do
      stub_list([11])

      patch "#{base_url}/encomendas/10", params: params.merge(dados: {}), headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(a_request(:patch, /vialog\.test/)).not_to have_been_made
    end

    it 'finds a code beyond the first page' do
      stub_list((100..119).to_a, total: 21)
      stub_list([10], pagina: 2, total: 21)
      stub_request(:get, "#{crm_url}/encomendas/10").to_return(status: 200, body: { encomenda: {} }.to_json)

      get "#{base_url}/encomendas/10", params: params, headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
    end

    it 'forwards the logged user in the headers, ignoring params' do
      stub_list([10])
      upstream = stub_request(:get, "#{crm_url}/encomendas/10")
                 .with(headers: { 'X-CRM-User-Id' => agent.id.to_s, 'X-CRM-Conversation-Id' => conversation.display_id.to_s })
                 .to_return(status: 200, body: { encomenda: {} }.to_json)

      get "#{base_url}/encomendas/10", params: params.merge(crmUserId: 999), headers: agent.create_new_auth_token

      expect(upstream).to have_been_requested
    end

    it 'does not turn a ViaLog 401 into a 401' do
      stub_list([10])
      stub_request(:get, "#{crm_url}/encomendas/10")
        .to_return(status: 401, body: { error: 'não vinculado', code: 'USUARIO_NAO_VINCULADO' }.to_json)

      get "#{base_url}/encomendas/10", params: params, headers: agent.create_new_auth_token

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['code']).to eq('USUARIO_NAO_VINCULADO')
    end

    it 'creates a private note after saving, without personal values' do
      stub_list([10])
      alteracoes = [
        { campo: 'statusEntrega', label: 'Status de entrega', antes: 'Aguardando', depois: 'Entregue' },
        { campo: 'destinatarioNome', label: 'Destinatário', antes: 'Ana', depois: 'Maria' }
      ]
      stub_request(:patch, "#{crm_url}/encomendas/10")
        .with(body: { dados: { statusEntrega: 'ENTREGUE' }, atualizadoEm: 'x' }.to_json)
        .to_return(status: 200, body: { ok: true, alteracoes: alteracoes }.to_json)

      patch "#{base_url}/encomendas/10",
            params: params.merge(dados: { statusEntrega: 'ENTREGUE' }, atualizadoEm: 'x'),
            headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      note = conversation.messages.where(private: true).last
      expect(note.content).to eq("📦 Encomenda #10 editada por #{agent.name}: Status de entrega → Entregue; Destinatário atualizado")
    end
  end
end
