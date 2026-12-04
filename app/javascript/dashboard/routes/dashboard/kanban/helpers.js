// ponytail: formatos fixos em pt-BR/BRL (fork brasileiro); usar o locale da conta se virar multi-idioma.
export const money = value =>
  Number(value || 0).toLocaleString('pt-BR', {
    style: 'currency',
    currency: 'BRL',
  });

// created_at vem em segundos (unix).
export const formatDate = unix =>
  unix ? new Date(unix * 1000).toLocaleDateString('pt-BR') : '';

// Prazo do card: 'none' | 'overdue' | 'today' | 'tomorrow' | 'future'.
// `dueOn` é 'AAAA-MM-DD' (data sem fuso).
export const dueStatus = (dueOn, now = new Date()) => {
  if (!dueOn) return { kind: 'none', label: '' };
  const [y, m, d] = dueOn.split('-').map(Number);
  const due = new Date(y, m - 1, d);
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const diff = Math.round((due - today) / 86400000);
  const label = due.toLocaleDateString('pt-BR');
  if (diff < 0) return { kind: 'overdue', label };
  if (diff === 0) return { kind: 'today', label };
  if (diff === 1) return { kind: 'tomorrow', label };
  return { kind: 'future', label };
};

// Duração compacta para a tela do SDR: "45 s", "12 min", "3 h 20 min", "2 d 4 h".
export const formatDuration = seconds => {
  if (seconds === null || seconds === undefined) return '—';
  const total = Math.max(0, Math.round(seconds));
  const days = Math.floor(total / 86400);
  const hours = Math.floor((total % 86400) / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  if (days) return hours ? `${days} d ${hours} h` : `${days} d`;
  if (hours) return minutes ? `${hours} h ${minutes} min` : `${hours} h`;
  if (minutes) return `${minutes} min`;
  return `${total} s`;
};

// Segundos desde um instante unix (segundos).
export const secondsSince = (unix, now = Date.now()) =>
  unix ? Math.max(0, now / 1000 - unix) : null;
