# Smoke test do Kanban de Leads (models, serviços e listener).
# Uso (container): bundle exec rails runner script/kanban_smoke.rb
# Roda numa transação desfeita no fim: não deixa dados no banco.

def check(desc)
  raise "FALHOU: #{desc}" unless yield

  puts "ok - #{desc}"
end

def new_conversation(account, inbox, contact)
  contact_inbox = ContactInboxBuilder.new(contact: contact, inbox: inbox).perform
  Conversation.create!(account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox)
end

ActiveRecord::Base.transaction do
  account = Account.create!(name: 'Kanban Smoke')
  inbox = Inbox.create!(account: account, name: 'Smoke API', channel: Channel::Api.create!(account: account))

  # Funis
  p1 = KanbanPipeline.ensure_default!(account)
  check('funil padrão com 6 etapas (open..won/lost)') do
    p1.stages.count == 6 && p1.stages.first.open? && p1.stages.where(kind: :won).one? && p1.stages.last.lost?
  end
  check('ensure_default! não duplica') { KanbanPipeline.ensure_default!(account) == p1 && account.kanban_pipelines.count == 1 }
  p2 = KanbanPipeline.create_with_stages!(account, 'Pós-venda')
  check('segundo funil vai para o fim') { p2.position == 1 }
  account.kanban_pipelines.reorder_by_ids!([p2.id, p1.id])
  check('reorder de funis') { account.kanban_pipelines.reload.map(&:id) == [p2.id, p1.id] }

  # Cliente com 2 contatos
  c1 = account.contacts.create!(name: 'Ana Claro', phone_number: '+5586999990001')
  c2 = account.contacts.create!(name: 'Ana Vivo', phone_number: '+5586999990002')
  customer = account.customers.create!(name: 'Ana Transportes')
  customer.add_contacts!(account.contacts.where(id: [c1.id, c2.id]))
  check('cliente com 2 contatos') { customer.contacts.count == 2 && c1.reload.customer == customer }

  # 2 leads para o mesmo contato
  stage = p1.stages.first
  l1 = Lead.create!(account: account, stage: stage, contact: c1, title: 'Frete 1', value: 100)
  l2 = Lead.create!(account: account, stage: stage, contact: c1, title: 'Frete 2', value: 50)
  check('2 leads do mesmo contato com pipeline e cliente denormalizados') do
    c1.leads.count == 2 && l1.pipeline_id == p1.id && l1.customer_id == customer.id && customer.leads.count == 2
  end
  check('novo lead entra no topo (D8)') { l2.position < l1.position }

  # Mover / closed_at (D7)
  won = p1.stages.find_by!(kind: :won)
  l1.move_to!(won, 0)
  check('mover para won preenche closed_at') { l1.stage_id == won.id && l1.closed_at.present? }
  l1.move_to!(stage, 1)
  check('voltar para open limpa closed_at e respeita posição') do
    l1.closed_at.nil? && Lead.where(stage_id: stage.id).order(:position).pluck(:id) == [l2.id, l1.id]
  end
  won.update!(kind: :lost)
  check('validação de kind inválido') { !KanbanStage.new(kind: 'xyz').valid? }

  # Labels
  l2.update!(label_list: ['vip'])
  check('labels no lead') { l2.reload.label_list == ['vip'] && Lead.tagged_with('vip', on: :labels).count == 1 }

  # Lead automático (D4) via listener
  c3 = account.contacts.create!(name: 'Bruno', phone_number: '+5586999990003')
  conv = new_conversation(account, inbox, c3)
  event = Events::Base.new('conversation.created', Time.zone.now, conversation: conv)
  KanbanLeadListener.instance.conversation_created(event)
  auto = c3.leads.first
  check('auto-lead no primeiro funil (ordem do usuário), 1ª etapa, vinculado') do
    auto && auto.pipeline_id == p2.id && auto.stage_id == p2.stages.first.id && auto.conversation_id == conv.id && auto.title == 'Bruno'
  end
  KanbanLeadListener.instance.conversation_created(event)
  check('contato com lead aberto não ganha outro') { c3.leads.count == 1 }
  check('listener está registrado no AsyncDispatcher') { AsyncDispatcher.new.listeners.include?(KanbanLeadListener.instance) }

  group = account.contacts.create!(name: 'Grupo', identifier: '120363000000000000@g.us')
  KanbanLeadListener.instance.conversation_created(
    Events::Base.new('conversation.created', Time.zone.now, conversation: new_conversation(account, inbox, group))
  )
  check('grupo @g.us não gera lead') { group.leads.none? }

  # Card JSON
  new_conversation(account, inbox, c1) # dá inbox de fallback aos leads sem conversa
  cards = LeadCardsBuilder.new(account.leads.order(:id)).perform
  keys = %i[id title value priority due_on position created_at last_activity_at labels unread pipeline_id stage_id
            contact customer conversation_id inbox assignee]
  check('card com as chaves do contrato') { cards.all? { |c| c.keys == keys } }
  card_auto = cards.find { |c| c[:id] == auto.id }
  card_l1 = cards.find { |c| c[:id] == l1.id }
  check('card: conversation_id = display_id e inbox da conversa') do
    card_auto[:conversation_id] == conv.reload.display_id && card_auto[:inbox][:id] == inbox.id
  end
  check('card: inbox de fallback e cliente') do
    card_l1[:conversation_id].nil? && card_l1[:inbox][:id] == inbox.id && card_l1[:customer][:name] == 'Ana Transportes' &&
      card_l1[:value] == '100.0'
  end

  # Apagar etapa move leads para a primeira (não apaga a última)
  second = p1.stages.second
  l2.move_to!(second, 0)
  second.destroy_moving_leads!
  check('apagar etapa move leads para a 1ª') { l2.reload.stage_id == stage.id }
  solo = KanbanPipeline.create!(account: account, name: 'Solo')
  only = solo.stages.create!(account: account, name: 'Única')
  check('não apaga a última etapa') { only.destroy_moving_leads! == false && only.persisted? }

  # Desvincular / apagar cliente
  customer.remove_contacts!(Contact.where(id: c2.id))
  check('desvincular contato') { c2.reload.customer_id.nil? && customer.contacts.count == 1 }
  customer.destroy!
  check('apagar cliente desvincula contatos e leads') { c1.reload.customer_id.nil? && l1.reload.customer_id.nil? }

  p1.destroy!
  check('apagar funil apaga seus leads e etapas') { !Lead.exists?(l1.id) && KanbanStage.where(pipeline_id: p1.id).none? }

  puts 'SMOKE OK'
  raise ActiveRecord::Rollback
end
