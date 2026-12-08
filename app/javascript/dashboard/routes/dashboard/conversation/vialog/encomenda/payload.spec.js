import { describe, expect, it } from 'vitest';
import {
  diffDados,
  fieldErrors,
  historyChanges,
  restoreValues,
  statusPayload,
  toForm,
  validate,
} from './payload';

const encomenda = {
  destinatarioNome: 'Maria',
  destinatarioEndereco: null,
  linhaId: 'l1',
  cidadeId: 'c1',
  viagemId: 'v1',
  valorFrete: '50.00',
  valorMercadoria: '100.00',
  volumes: 2,
  tipoEmbalagem: 'CAIXAS',
  itens: null,
  statusEntrega: 'AGUARDANDO',
  statusPagamento: 'PENDENTE',
  dataPagamento: null,
  parcelasBoleto: null,
  anexos: ['https://x/a.pdf'],
};

const forms = () => [toForm(encomenda), toForm(encomenda)];

describe('diffDados', () => {
  it('is empty when nothing changed', () => {
    expect(diffDados(...forms())).toEqual({});
  });

  it('sends only the changed fields', () => {
    const [original, form] = forms();
    form.statusEntrega = 'ENTREGUE';
    expect(diffDados(original, form)).toEqual({ statusEntrega: 'ENTREGUE' });
  });

  it('derives volumes and subtotal from items', () => {
    const [original, form] = forms();
    form.itens[0].quantidade = 3;
    form.itens[0].valorUnitario = '10';
    const dados = diffDados(original, form);
    expect(Object.keys(dados).sort()).toEqual([
      'itens',
      'valorMercadoria',
      'volumes',
    ]);
    expect(dados.volumes).toBe(3);
    expect(dados.valorMercadoria).toBe('30.00');
  });

  it('zeroes the freight when it is not charged', () => {
    const [original, form] = forms();
    form.naoCobraFrete = true;
    expect(diffDados(original, form)).toEqual({
      naoCobraFrete: true,
      valorFrete: '0',
    });
  });

  it('drops the installments when the method is no longer boleto', () => {
    const data = {
      ...encomenda,
      formaPagamento: 'Boleto',
      parcelasBoleto: [{ vencimento: '2026-01-10', status: 'PENDENTE' }],
    };
    const form = { ...toForm(data), formaPagamento: 'PIX' };
    expect(diffDados(toForm(data), form)).toEqual({
      formaPagamento: 'PIX',
      parcelasBoleto: null,
    });
  });

  it('can clear a field', () => {
    const [original, form] = forms();
    form.anexos = [];
    form.viagemId = '';
    expect(diffDados(original, form)).toEqual({ anexos: [], viagemId: '' });
  });
});

describe('statusPayload', () => {
  it('carries only the broker fields', () => {
    expect(Object.keys(statusPayload(toForm(encomenda)))).toEqual([
      'statusEntrega',
      'statusPagamento',
      'formaPagamento',
      'dataPagamento',
      'anexos',
    ]);
  });
});

describe('validate', () => {
  it('requires method and date when paid', () => {
    const form = { ...toForm(encomenda), statusPagamento: 'PAGO' };
    expect(validate(form)).toEqual({
      formaPagamento: 'PAYMENT_METHOD',
      dataPagamento: 'PAYMENT_DATE',
    });
    expect(validate({ ...form, formaPagamento: 'Boleto' })).toEqual({});
  });

  it('ignores the locked fields in broker mode', () => {
    const form = { ...toForm(encomenda), viagemId: '' };
    expect(validate(form)).toEqual({ viagemId: 'REQUIRED' });
    expect(validate(form, { corretor: true })).toEqual({});
  });
});

describe('history', () => {
  const changes = historyChanges({
    diff: {
      destinatarioNome: { before: '[REDACTED]', after: '[REDACTED]' },
      statusEntrega: { before: 'EM_TRANSITO', after: 'AGUARDANDO' },
      valorFrete: { before: '0', after: '50' },
    },
  });

  it('restores previous values, skipping redacted ones', () => {
    const form = restoreValues(toForm(encomenda), changes);
    expect(form.destinatarioNome).toBe('Maria');
    expect(form.statusEntrega).toBe('EM_TRANSITO');
    expect(form.naoCobraFrete).toBe(true);
  });

  it('restores only allowed fields', () => {
    const form = restoreValues(toForm(encomenda), changes, ['statusEntrega']);
    expect(form.naoCobraFrete).toBe(false);
  });
});

describe('fieldErrors', () => {
  it('accepts a list or a map', () => {
    expect(fieldErrors([{ campo: 'viagemId', mensagem: 'x' }])).toEqual({
      viagemId: 'x',
    });
    expect(fieldErrors({ viagemId: ['x'] })).toEqual({ viagemId: 'x' });
  });
});
