require 'rails_helper'

RSpec.describe Kanban::StageAutomationService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:pipeline) { KanbanPipeline.create_with_stages!(account, 'Vendas') }
  let(:stage) { pipeline.stages.find_by(name: 'Proposta enviada') }
  let(:lead) { Lead.create!(account: account, stage: stage, contact: contact, conversation: conversation, title: 'Frete') }

  def run_actions(*actions)
    stage.update!(on_enter_actions: actions)
    described_class.new(lead: lead, stage: stage).perform
  end

  def inbox_agent
    agent = create(:user, account: account)
    create(:inbox_member, inbox: inbox, user: agent)
    agent
  end

  it 'sends a message and a private note in the conversation' do
    run_actions({ action_name: 'send_message', action_params: ['Olá!'] },
                { action_name: 'add_private_note', action_params: ['Lead qualificado'] })

    messages = conversation.messages.reload
    expect(messages.find_by(content: 'Olá!')).to have_attributes(message_type: 'outgoing', private: false)
    expect(messages.find_by(content: 'Lead qualificado')).to have_attributes(private: true)
  end

  it 'assigns the lead and the conversation to the agent' do
    agent = inbox_agent

    run_actions({ action_name: 'assign_agent', action_params: [agent.id] })

    expect(lead.reload.assignee_id).to eq(agent.id)
    expect(conversation.reload.assignee_id).to eq(agent.id)
  end

  it 'assigns only the lead when the agent cannot reach the inbox' do
    outsider = create(:user, account: account)

    run_actions({ action_name: 'assign_agent', action_params: [outsider.id] })

    expect(lead.reload.assignee_id).to eq(outsider.id)
    expect(conversation.reload.assignee_id).to be_nil
  end

  it 'rotates the team members that can reach the inbox' do
    team = create(:team, account: account)
    first = inbox_agent
    second = inbox_agent
    outsider = create(:user, account: account)
    [first, second, outsider].each { |agent| create(:team_member, team: team, user: agent) }
    stage.update!(on_enter_actions: [{ action_name: 'round_robin_team', action_params: [team.id] }])

    assignees = Array.new(3) do
      described_class.new(lead: lead, stage: stage).perform
      lead.reload.assignee_id
    end

    expect(assignees.uniq).to contain_exactly(first.id, second.id)
    expect(assignees.first).to eq(assignees.last)
  end

  it 'adds existing labels, sets the due date and assigns the team' do
    create(:label, account: account, title: 'quente')
    team = create(:team, account: account)

    run_actions({ action_name: 'add_label', action_params: %w[quente inexistente] },
                { action_name: 'due_in_days', action_params: [3] },
                { action_name: 'assign_team', action_params: [team.id] })

    expect(lead.reload.label_list).to eq(['quente'])
    expect(lead.due_on).to eq(Time.zone.today + 3.days)
    expect(conversation.reload).to have_attributes(label_list: ['quente'], team_id: team.id)
  end

  it 'skips conversation actions for a lead without conversation' do
    lead.update!(conversation: nil)

    expect { run_actions({ action_name: 'send_message', action_params: ['Olá!'] }) }.not_to change(Message, :count)
  end

  it 'does nothing when the lead already left the stage' do
    lead.update!(stage: pipeline.stages.first)

    expect { run_actions({ action_name: 'send_message', action_params: ['Olá!'] }) }.not_to change(Message, :count)
  end
end
