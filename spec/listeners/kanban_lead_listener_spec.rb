require 'rails_helper'

RSpec.describe KanbanLeadListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }

  def event(name)
    Events::Base.new(name, Time.zone.now, conversation: conversation)
  end

  it 'creates a lead for a new conversation and does not duplicate it when the conversation opens' do
    listener.conversation_created(event('conversation.created'))
    listener.conversation_opened(event('conversation.opened'))

    expect(Lead.where(conversation_id: conversation.id).count).to eq(1)
  end

  it 'creates a new lead when the conversation reopens after the lead was closed' do
    listener.conversation_created(event('conversation.created'))
    Lead.last.close!('won')

    listener.conversation_opened(event('conversation.opened'))

    expect(Lead.where(conversation_id: conversation.id).open_stage.count).to eq(1)
    expect(Lead.where(conversation_id: conversation.id).count).to eq(2)
  end

  it 'makes the open lead follow the conversation assignee' do
    listener.conversation_created(event('conversation.created'))
    conversation.update!(assignee: agent)

    listener.assignee_changed(event('assignee.changed'))

    expect(Lead.last.assignee_id).to eq(agent.id)
  end
end
