// Motivos de perda (D64). As chaves viram KANBAN.CLOSE.REASONS.<CHAVE>; o texto traduzido é o que fica gravado no lead.
export const OTHER_REASON = 'OTHER';
export const LOST_REASON_KEYS = [
  'PRICE',
  'NO_RESPONSE',
  'COMPETITOR',
  'NO_INTEREST',
  'OUT_OF_PROFILE',
  OTHER_REASON,
];

// Automações de etapa (D65). `param` diz qual campo o formulário mostra.
export const STAGE_ACTIONS = [
  { name: 'send_message', param: 'text' },
  { name: 'add_private_note', param: 'text' },
  { name: 'assign_agent', param: 'agent' },
  { name: 'assign_team', param: 'team' },
  { name: 'round_robin_team', param: 'team' },
  { name: 'add_label', param: 'label' },
  { name: 'due_in_days', param: 'days' },
  { name: 'send_webhook_event', param: 'url' },
];

// Períodos das métricas do SDR (dias; 1 = hoje).
export const SDR_PERIODS = [1, 7, 30];
