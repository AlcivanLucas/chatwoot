import { dueStatus, money } from '../helpers';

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
