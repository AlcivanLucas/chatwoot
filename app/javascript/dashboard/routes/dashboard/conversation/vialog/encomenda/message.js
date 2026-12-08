// Mensagem do botão "Inserir link". Linhas sem dado no ViaLog são omitidas.
const formatDate = date => date.split('-').reverse().join('/');

const formatMoney = value =>
  Number(value).toLocaleString('pt-BR', {
    style: 'currency',
    currency: 'BRL',
  });

export const paymentMessage = (encomenda, t) => {
  const { volumes, origem, dataViagem, valorFrete, linkRastreio } = encomenda;
  const details = [
    volumes && t('VIALOG.MESSAGE.VOLUMES', { value: volumes }),
    origem && t('VIALOG.MESSAGE.ORIGIN', { value: origem }),
    dataViagem && t('VIALOG.MESSAGE.TRIP', { value: formatDate(dataViagem) }),
    valorFrete &&
      t('VIALOG.MESSAGE.AMOUNT', { value: formatMoney(valorFrete) }),
  ].filter(Boolean);

  return [
    t('VIALOG.MESSAGE.INTRO'),
    details.join('\n'),
    `${t('VIALOG.MESSAGE.LINK')}\n${linkRastreio}`,
    t('VIALOG.MESSAGE.THANKS'),
  ]
    .filter(Boolean)
    .join('\n\n');
};
