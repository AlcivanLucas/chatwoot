import { paymentMessage } from './message';

const t = (key, params) => (params ? `${key}=${params.value}` : key);

describe('paymentMessage', () => {
  it('fills the template and omits missing lines', () => {
    const text = paymentMessage(
      {
        volumes: '1 caixa',
        origem: 'São Paulo',
        dataViagem: '2026-11-28',
        valorFrete: null,
        linkRastreio: 'https://x/rastreio/a',
      },
      t
    );
    expect(text).toContain('VIALOG.MESSAGE.TRIP=28/11/2026');
    expect(text).toContain('VIALOG.MESSAGE.LINK\nhttps://x/rastreio/a');
    expect(text).not.toContain('AMOUNT');
  });
});
