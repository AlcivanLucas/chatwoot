import { dueStatus, money, formatDuration, secondsSince } from '../helpers';

describe('kanban helpers', () => {
  const now = new Date(2026, 11, 1, 15, 30); // 01/12/2026 15:30

  it('classifica o prazo do lead', () => {
    expect(dueStatus(null, now).kind).toBe('none');
    expect(dueStatus('2026-11-30', now).kind).toBe('overdue');
    expect(dueStatus('2026-12-01', now).kind).toBe('today');
    expect(dueStatus('2026-12-02', now).kind).toBe('tomorrow');
    expect(dueStatus('2026-12-10', now)).toEqual({
      kind: 'future',
      label: '10/12/2026',
    });
  });

  it('formata valores em reais', () => {
    expect(money('450.0').replace(/\s/g, ' ')).toBe('R$ 450,00');
    expect(money(null).replace(/\s/g, ' ')).toBe('R$ 0,00');
  });
});

describe('formatDuration', () => {
  it('formata durações compactas', () => {
    expect(formatDuration(null)).toBe('—');
    expect(formatDuration(45)).toBe('45 s');
    expect(formatDuration(12 * 60 + 5)).toBe('12 min');
    expect(formatDuration(3 * 3600)).toBe('3 h');
    expect(formatDuration(3 * 3600 + 20 * 60)).toBe('3 h 20 min');
    expect(formatDuration(2 * 86400 + 4 * 3600)).toBe('2 d 4 h');
  });

  it('calcula segundos desde um instante', () => {
    expect(secondsSince(null)).toBeNull();
    expect(secondsSince(1000, 1060 * 1000)).toBe(60);
  });
});
