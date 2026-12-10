def check(desc) = (yield ? puts("ok - #{desc}") : raise("FALHOU: #{desc}"))
ActiveRecord::Base.transaction do
  acc = Account.first
  channel = Channel::Api.create!(account: acc, webhook_url: 'http://evo.test/chatwoot/webhook/inst-teste')
  inbox = Inbox.create!(account: acc, name: 'Evo Media Smoke', channel: channel)
  contact = acc.contacts.create!(name: 'Smoke M', identifier: '5586933334444@s.whatsapp.net')
  ci = ContactInbox.create!(contact: contact, inbox: inbox, source_id: SecureRandom.uuid)
  conv = Conversation.create!(account: acc, inbox: inbox, contact: contact, contact_inbox: ci)
  acc.hooks.create!(app_id: 'evolution_history', status: :enabled, settings: { 'api_key' => 'x' })
  png = Base64.strict_encode64(File.binread('/app/public/dashboard/images/integrations/vialog.png'))
  recs = [
    { 'key' => { 'id' => 'IMG1', 'fromMe' => false }, 'messageType' => 'imageMessage', 'message' => { 'imageMessage' => { 'caption' => 'foto da caixa' } }, 'messageTimestamp' => 1.day.ago.to_i },
    { 'key' => { 'id' => 'DOC1', 'fromMe' => true }, 'messageType' => 'documentMessage', 'message' => { 'documentMessage' => { 'fileName' => 'nota.pdf' } }, 'messageTimestamp' => 2.days.ago.to_i },
    { 'key' => { 'id' => 'TXT1', 'fromMe' => false }, 'messageType' => 'conversation', 'message' => { 'conversation' => 'só texto' }, 'messageTimestamp' => 3.days.ago.to_i }
  ]
  Evolution::HistoryImporter.define_method(:find_messages) { |_where, _page, _offset| [] }
  Evolution::HistoryImporter.define_method(:fetch_page) { |_jid, page| page == 1 ? recs : [] }
  Evolution::HistoryImporter.define_method(:download_media) do |id|
    id == 'IMG1' ? { 'base64' => png, 'mimetype' => 'image/png' } : { 'base64' => Base64.strict_encode64('%PDF-1.4 teste'), 'mimetype' => 'application/pdf', 'fileName' => 'nota.pdf' }
  end
  Rails.cache.clear
  jobs = []
  ActiveJob::Base.queue_adapter = :test
  n = Evolution::HistoryImporter.for(conv).import!(needed: 20)
  enq = ActiveJob::Base.queue_adapter.enqueued_jobs
  check("gravou 3 mensagens (#{n})") { n == 3 }
  check('enfileirou só o job de mídia (nada de SendReply/Webhook)') { enq.map { |j| j[:job] || j['job_class'] }.map(&:to_s).uniq == ['Evolution::HistoryMediaJob'] }
  ids = enq.first[:args][1]
  check('job recebe só as 2 mídias') { ids.size == 2 }
  broadcasts = 0
  ActionCableListener.instance.define_singleton_method(:message_updated) { |_e| broadcasts += 1 }
  Evolution::HistoryMediaJob.perform_now(conv.id, ids)
  img = conv.messages.find_by(source_id: 'WAID:IMG1')
  doc = conv.messages.find_by(source_id: 'WAID:DOC1')
  check('imagem virou anexo image com a legenda preservada') { img.attachments.first&.image? && img.attachments.first.file.attached? && img.content == 'foto da caixa' }
  check('documento virou anexo file e o indicador saiu') { doc.attachments.first&.file? && doc.attachments.first.file.filename.to_s == 'nota.pdf' && doc.content.nil? }
  check('tela avisada 2 vezes pelo ActionCable') { broadcasts == 2 }
  Evolution::HistoryMediaJob.perform_now(conv.id, ids)
  check('rodar de novo não duplica anexos') { img.reload.attachments.count == 1 && doc.reload.attachments.count == 1 }
  check('texto continua sem anexo') { conv.messages.find_by(source_id: 'WAID:TXT1').attachments.none? }
  # mídia antiga: o download falha e o indicador avisa
  old = conv.messages.create!(account: acc, inbox: inbox, message_type: :incoming, sender: contact, content: "🎤 Áudio", source_id: 'WAID:OLD1', created_at: 30.days.ago)
  Evolution::HistoryImporter.define_method(:download_media) { |_id| raise Evolution::HistoryImporter::Error, 'Failed to fetch stream' }
  Evolution::HistoryMediaJob.perform_now(conv.id, [old.id])
  check('mídia expirada fica marcada como indisponível') { old.reload.content == "🎤 Áudio #{Evolution::HistoryMediaJob::UNAVAILABLE}" && old.attachments.none? }
  Evolution::HistoryMediaJob.perform_now(conv.id, [old.id])
  check('não marca duas vezes') { old.reload.content.scan('não disponível').size == 1 }
  puts 'MEDIA SMOKE OK'
  raise ActiveRecord::Rollback
end
