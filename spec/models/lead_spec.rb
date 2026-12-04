require 'rails_helper'

RSpec.describe Lead do
  let(:account) { create(:account) }
  let(:pipeline) { KanbanPipeline.create_with_stages!(account, 'Vendas') }
  let(:stages) { pipeline.stages.index_by(&:name) }
  let(:contact) { create(:contact, account: account, name: 'Ana') }
  let(:agent) { create(:user, account: account) }

  def create_lead(stage_name, **attrs)
    described_class.create!(account: account, stage: stages[stage_name], contact: contact, title: 'Frete', **attrs)
  end

  describe '.sync_for_conversation' do
    let(:inbox) { create(:inbox, account: account) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    it 'creates the lead in the first stage of the first pipeline when the inbox has no route' do
      pipeline
      lead = described_class.sync_for_conversation(conversation)

      expect(lead).to have_attributes(stage_id: stages['Novo'].id, conversation_id: conversation.id, title: 'Ana')
    end

    it 'creates the lead in the entry stage of the pipeline routed to the inbox' do
      pipeline
      support = KanbanPipeline.create_with_stages!(account, 'Suporte')
      entry = support.stages.second
      KanbanInboxRoute.create!(account: account, inbox: inbox, stage: entry)

      lead = described_class.sync_for_conversation(conversation)

      expect(lead).to have_attributes(pipeline_id: support.id, stage_id: entry.id)
    end

    it 'links a new conversation to the open lead of the contact in the same pipeline' do
      lead = create_lead('Qualificando')

      expect { described_class.sync_for_conversation(conversation) }.not_to change(described_class, :count)
      expect(lead.reload.conversation_id).to eq(conversation.id)
    end

    it 'creates a new lead when the previous one is closed' do
      create_lead('Perdido')

      expect { described_class.sync_for_conversation(conversation) }.to change(described_class, :count).by(1)
    end

    it 'ignores WhatsApp groups' do
      contact.update!(identifier: '120363000000000000@g.us')

      expect { described_class.sync_for_conversation(conversation) }.not_to change(described_class, :count)
    end
  end

  describe '.follow_conversation_assignee' do
    it 'copies the conversation assignee to its open leads' do
      conversation = create(:conversation, account: account, contact: contact, assignee: agent)
      open_lead = create_lead('Novo', conversation: conversation)
      closed_lead = create_lead('Ganho', conversation: conversation)

      described_class.follow_conversation_assignee(conversation)

      expect(open_lead.reload.assignee_id).to eq(agent.id)
      expect(closed_lead.reload.assignee_id).to be_nil
    end
  end

  describe '#close!' do
    it 'moves a lost lead to the lost stage with the reason' do
      lead = create_lead('Negociação')

      lead.close!('lost', lost_reason: 'Preço')

      expect(lead).to have_attributes(stage_id: stages['Perdido'].id, lost_reason: 'Preço')
      expect(lead.closed_at).to be_present
    end

    it 'moves a won lead to the won stage with the value and no reason' do
      lead = create_lead('Negociação')

      lead.close!('won', lost_reason: 'ignorado', value: '1500')

      expect(lead).to have_attributes(stage_id: stages['Ganho'].id, lost_reason: nil, value: 1500)
    end

    it 'clears the lost reason when the lead is reopened' do
      lead = create_lead('Perdido', lost_reason: 'Preço')

      lead.move_to!(stages['Novo'], 0)

      expect(lead).to have_attributes(lost_reason: nil, closed_at: nil)
    end

    it 'raises when the pipeline has no stage of that kind' do
      lead = create_lead('Novo')
      stages['Ganho'].update!(kind: :open)

      expect { lead.close!('won') }.to raise_error(described_class::StageNotFound)
    end
  end

  describe '#qualify!' do
    it 'moves the lead to the first open stage outside qualification' do
      lead = create_lead('Qualificando')

      lead.qualify!

      expect(lead.stage_id).to eq(stages['Proposta enviada'].id)
    end
  end

  describe 'stage events' do
    it 'records the creation with the owner' do
      lead = create_lead('Novo', assignee: agent)

      expect(lead.events.pluck(:kind, :owner_id)).to eq([['created', agent.id]])
    end

    it 'credits the qualification to the owner before the change' do
      closer = create(:user, account: account)
      lead = create_lead('Qualificando', assignee: agent)

      lead.update!(stage: stages['Proposta enviada'], assignee: closer)

      expect(lead.events.qualified.pluck(:owner_id, :from_stage_id)).to eq([[agent.id, stages['Qualificando'].id]])
    end

    it 'records qualified and won when a qualification lead is won directly' do
      lead = create_lead('Novo')

      lead.update!(stage: stages['Ganho'])

      expect(lead.events.where.not(kind: :created).pluck(:kind)).to contain_exactly('qualified', 'won')
    end

    it 'records disqualified from qualification and lost from later stages' do
      disqualified = create_lead('Novo')
      lost = create_lead('Negociação')

      disqualified.update!(stage: stages['Perdido'])
      lost.update!(stage: stages['Perdido'])

      expect(disqualified.events.last.kind).to eq('disqualified')
      expect(lost.events.last.kind).to eq('lost')
    end

    it 'records the acting user' do
      Current.user = agent
      lead = create_lead('Novo')

      expect(lead.events.last.actor_id).to eq(agent.id)
    ensure
      Current.reset
    end
  end

  describe 'stage automations' do
    it 'enqueues the automation when the lead enters a stage with actions' do
      stages['Proposta enviada'].update!(on_enter_actions: [{ action_name: 'due_in_days', action_params: [2] }])
      lead = create_lead('Novo')

      expect { lead.move_to!(stages['Proposta enviada'], 0) }
        .to have_enqueued_job(Kanban::StageAutomationJob).with(lead.id, stages['Proposta enviada'].id)
    end

    it 'does not enqueue for stages without actions or saves without a stage change' do
      lead = create_lead('Novo')

      expect { lead.move_to!(stages['Qualificando'], 0) }.not_to have_enqueued_job(Kanban::StageAutomationJob)
      expect { lead.update!(title: 'Outro') }.not_to have_enqueued_job(Kanban::StageAutomationJob)
    end
  end
end
