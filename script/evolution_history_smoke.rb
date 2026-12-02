# Smoke do importador de histórico (dados simulados). Roda numa transação desfeita.
def check(desc) = (yield ? puts("ok - #{desc}") : raise("FALHOU: #{desc}"))
ActiveRecord::Base.transaction do
  acc = Account.first
  channel = Channel::Api.create!(account: acc, webhook_url: 'http://evo.test/chatwoot/webhook/inst-teste')
  inbox = Inbox.create!(account: acc, name: 'Evo Smoke', channel: channel)
  contact = acc.contacts.create!(name: 'Smoke', identifier: '5586911112222@s.whatsapp.net', phone_number: '+5586911112222')
  ci = ContactInbox.create!(contact: contact, inbox: inbox, source_id: SecureRandom.uuid)
  conv = Conversation.create!(account: acc, inbox: inbox, contact: contact, contact_inbox: ci)
  base = Time.zone.parse('2026-12-01 12:00')
  # 3 mensagens "atuais" já no Chatwoot
  3.times { |i| conv.messages.create!(account: acc, inbox: inbox, message_type: :incoming, sender: contact, content: "atual #{i}", created_at: base + i.minutes) }
  acc.hooks.create!(app_id: 'evolution_history', status: :enabled, settings: { 'api_key' => 'x' })
  # Evolution simulada: 120 mensagens desc (mais nova primeiro), incluindo tipos variados
  all = (0...120).map do |i|
    t = (base - (i + 1).hours).to_i
    type, msg = case i % 6
                when 0 then ['conversation', { 'conversation' => "msg #{i}" }]
                when 1 then ['imageMessage', { 'imageMessage' => { 'caption' => "foto #{i}" } }]
                when 2 then ['documentMessage', { 'documentMessage' => { 'fileName' => "nf#{i}.pdf" } }]
                when 3 then ['reactionMessage', { 'reactionMessage' => {} }]
                when 4 then ['extendedTextMessage', { 'extendedTextMessage' => { 'text' => "link #{i}" } }]
                else ['audioMessage', { 'audioMessage' => {} }]
                end
    { 'key' => { 'id' => "ID#{i}", 'fromMe' => i.even?, 'remoteJid' => '5586911112222@s.whatsapp.net' }, 'messageType' => type, 'message' => msg, 'messageTimestamp' => t, 'pushName' => 'X' }
  end
  calls = Hash.new(0)
  # Evolution guarda tudo sob o @lid; o contato só tem o número. O lid é
  # descoberto pela busca por key.remoteJidAlt.
  lid = '99887766554433@lid'
  Evolution::HistoryImporter.define_method(:find_messages) do |where, _page, _offset|
    where.dig(:key, :remoteJidAlt) == '5586911112222@s.whatsapp.net' ? [{ 'key' => { 'remoteJid' => lid } }] : []
  end
  Evolution::HistoryImporter.define_method(:fetch_page) { |jid, page| calls[jid] += 1; jid == lid ? (all.each_slice(50).to_a[page - 1] || []) : [] }
  Rails.cache.clear
  enq_before = Sidekiq::Queue.all.sum(&:size)
  imp = Evolution::HistoryImporter.for(conv)
  check('importador aplicável à caixa API da Evolution') { imp.present? }
  check('descobre o @lid a partir do número') { imp.send(:remote_jids).include?(lid) }
  n1 = imp.import!(needed: 20)
  check("1º lote grava 20 (gravou #{n1})") { n1 == 20 }
  imported = conv.messages.where("(content_attributes #>> '{}')::jsonb ->> 'imported_from' = 'whatsapp_history'")
  check('reação é ignorada') { imported.none? { |m| m.content.blank? } }
  check('imagem vira indicador com legenda') { imported.any? { |m| m.content.start_with?('📷 Imagem') && m.content.include?('foto') } }
  check('documento mostra o nome') { imported.any? { |m| m.content.include?('📄 Documento: nf') } }
  check('fromMe vira saída, demais entrada do contato') { imported.where(message_type: :outgoing).any? && imported.where(message_type: :incoming, sender_id: contact.id).any? }
  check('tudo mais antigo que a conversa atual') { imported.maximum(:created_at) < base }
  n2 = Evolution::HistoryImporter.for(conv).import!(needed: 20)
  check("2º lote traz as seguintes, sem repetir (gravou #{n2})") { n2 == 20 && imported.reload.distinct.count(:source_id) == imported.count }
  # paginação por data: "antes" da mais antiga atual devolve as importadas mais novas primeiro
  oldest_current = conv.messages.where(content: 'atual 0').first
  page = MessageFinder.new(conv, ActionController::Parameters.new(before: oldest_current.id)).perform
  check('rolar para cima devolve 20 importadas em ordem cronológica') { page.size == 20 && page.map(&:created_at) == page.map(&:created_at).sort && page.last.created_at < base }
  check('nenhum job enfileirado (nada reenviado ao WhatsApp)') { Sidekiq::Queue.all.sum(&:size) == enq_before }
  20.times { Evolution::HistoryImporter.for(conv).import!(needed: 20) }
  total = imported.reload.count
  check("histórico esgota sem duplicar (#{total} = 100 sem reações)") { total == 100 }
  check('esgotado: não chama mais a Evolution') { c = calls.values.sum; Evolution::HistoryImporter.for(conv).import!(needed: 20); calls.values.sum == c }
  puts 'SMOKE OK'
  raise ActiveRecord::Rollback
end
