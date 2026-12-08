// Regras puras do formulário de encomenda (espelham o modal do ViaLog).

export const STATUS_ROUTE_FIELDS = [
  'statusEntrega',
  'statusPagamento',
  'formaPagamento',
  'dataPagamento',
  'anexos',
];

const TIPOS_EMBALAGEM = ['CAIXAS', 'FARDO', 'PACOTE', 'SACOLA', 'ENVELOPE'];
const TEXT_FIELDS = [
  'destinatarioNome',
  'destinatarioEndereco',
  'destinatarioWhatsapp',
  'clienteId',
  'linhaId',
  'cidadeOrigemId',
  'cidadeId',
  'viagemId',
  'redespachoDestino',
  'formaPagamento',
  'numeroNf',
  'numeroCte',
  'sintraDocumentoId',
  'observacao',
];

const text = value =>
  value === null || value === undefined ? '' : String(value);
const toTipoEnum = tipo => {
  const upper = text(tipo).trim().toUpperCase();
  return TIPOS_EMBALAGEM.includes(upper) ? upper : 'OUTRO';
};

export const newItem = () => ({
  id: `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 9)}`,
  tipo: '',
  quantidade: 1,
  valorUnitario: '',
});

export const toForm = encomenda => {
  const form = Object.fromEntries(
    TEXT_FIELDS.map(field => [field, text(encomenda[field])])
  );
  const frete = text(encomenda.valorFrete);
  const naoCobraFrete =
    !!encomenda.naoCobraFrete || (frete !== '' && Number(frete) === 0);
  const tipo = text(encomenda.tipoEmbalagem);
  const itens = encomenda.itens?.length
    ? encomenda.itens
    : [
        {
          id: 'legado',
          tipo: tipo.charAt(0) + tipo.slice(1).toLowerCase(),
          quantidade: encomenda.volumes || 1,
        },
      ];

  return {
    ...form,
    itens: itens.map(item => ({
      ...item,
      valorUnitario: text(item.valorUnitario),
    })),
    valorMercadoria: text(encomenda.valorMercadoria),
    valorFrete: naoCobraFrete ? '' : frete,
    naoCobraFrete,
    redespacho: !!encomenda.redespacho,
    ocultarQuantidadeVolumesEtiqueta:
      !!encomenda.ocultarQuantidadeVolumesEtiqueta,
    tipoFrete: encomenda.tipoFrete || 'FOB',
    statusEntrega: encomenda.statusEntrega || 'AGUARDANDO',
    statusPagamento: encomenda.statusPagamento || 'PENDENTE',
    dataPagamento: text(encomenda.dataPagamento).slice(0, 10),
    parcelasBoleto: (encomenda.parcelasBoleto || []).map(p => ({ ...p })),
    anexos: [...(encomenda.anexos || [])],
  };
};

export const totalVolumes = itens =>
  itens.reduce((total, item) => total + (Number(item.quantidade) || 0), 0);

export const hasUnitValues = itens =>
  itens.some(item => text(item.valorUnitario) !== '');

export const subtotal = form =>
  hasUnitValues(form.itens)
    ? form.itens
        .reduce(
          (total, item) =>
            total +
            (Number(item.valorUnitario) || 0) * Number(item.quantidade || 0),
          0
        )
        .toFixed(2)
    : text(form.valorMercadoria);

// Formulário -> campos do EncomendaInput do ViaLog.
export const toDados = form => ({
  ...Object.fromEntries(TEXT_FIELDS.map(field => [field, text(form[field])])),
  itens: form.itens.map(item => ({
    id: item.id,
    tipo: item.tipo,
    quantidade: Number(item.quantidade),
    valorUnitario: text(item.valorUnitario),
  })),
  volumes: totalVolumes(form.itens),
  tipoEmbalagem: toTipoEnum(form.itens[0]?.tipo),
  valorMercadoria: subtotal(form),
  valorFrete: form.naoCobraFrete ? '0' : text(form.valorFrete),
  naoCobraFrete: form.naoCobraFrete,
  redespacho: form.redespacho,
  ocultarQuantidadeVolumesEtiqueta: form.ocultarQuantidadeVolumesEtiqueta,
  tipoFrete: form.tipoFrete,
  statusEntrega: form.statusEntrega,
  statusPagamento: form.statusPagamento,
  dataPagamento: text(form.dataPagamento),
  parcelasBoleto:
    form.formaPagamento === 'Boleto'
      ? form.parcelasBoleto.map(p => ({ ...p }))
      : null,
  anexos: [...form.anexos],
});

// Só o que o atendente mudou.
export const diffDados = (original, current) => {
  const before = toDados(original);
  return Object.fromEntries(
    Object.entries(toDados(current)).filter(
      ([key, value]) => JSON.stringify(value) !== JSON.stringify(before[key])
    )
  );
};

export const statusPayload = form => {
  const dados = toDados(form);
  return Object.fromEntries(
    STATUS_ROUTE_FIELDS.map(field => [field, dados[field]])
  );
};

// { campo: chave em VIALOG.EDIT.ERRORS }
export const validate = (form, { corretor = false } = {}) => {
  const errors = {};
  if (form.statusPagamento === 'PAGO') {
    if (!form.formaPagamento.trim()) errors.formaPagamento = 'PAYMENT_METHOD';
    if (form.formaPagamento !== 'Boleto' && !form.dataPagamento) {
      errors.dataPagamento = 'PAYMENT_DATE';
    }
  }
  if (corretor) return errors;

  if (form.destinatarioNome.trim().length < 2) {
    errors.destinatarioNome = 'REQUIRED';
  }
  if (
    form.destinatarioWhatsapp &&
    !/^\d{10,11}$/.test(form.destinatarioWhatsapp)
  ) {
    errors.destinatarioWhatsapp = 'WHATSAPP';
  }
  ['linhaId', 'cidadeId', 'viagemId'].forEach(field => {
    if (!form[field]) errors[field] = 'REQUIRED';
  });
  if (!form.naoCobraFrete && !(Number(form.valorFrete) > 0)) {
    errors.valorFrete = 'FREIGHT';
  }
  if (form.itens.some(item => !(Number(item.quantidade) >= 1))) {
    errors.itens = 'QUANTITY';
  }
  return errors;
};

export const gerarParcelas = (quantidade, primeiroVencimento) => {
  const n = Math.min(48, Math.max(1, parseInt(quantidade, 10) || 1));
  return Array.from({ length: n }, (_, i) => {
    const date = new Date(`${primeiroVencimento}T12:00:00`);
    date.setMonth(date.getMonth() + i);
    return {
      vencimento: date.toISOString().slice(0, 10),
      status: 'PENDENTE',
    };
  });
};

// Alterações de um item do histórico: aceita diff {campo: {before, after}},
// diff em lista [{campo, antes, depois}] ou os objetos antes/depois.
export const historyChanges = entry => {
  if (Array.isArray(entry.diff)) return entry.diff;
  if (entry.diff) {
    return Object.entries(entry.diff).map(([campo, change]) => ({
      campo,
      antes: change.before ?? change.antes ?? null,
      depois: change.after ?? change.depois ?? null,
    }));
  }
  const antes = entry.antes || {};
  const depois = entry.depois || {};
  return Object.keys(depois)
    .filter(k => JSON.stringify(antes[k]) !== JSON.stringify(depois[k]))
    .map(campo => ({
      campo,
      antes: antes[campo] ?? null,
      depois: depois[campo] ?? null,
    }));
};

// Copia os valores anteriores para o formulário (nada é salvo). Valores
// mascarados pela auditoria são ignorados.
export const restoreValues = (form, changes, allowed) => {
  const next = { ...form };
  changes.forEach(({ campo, antes }) => {
    if (!(campo in form) || (allowed && !allowed.includes(campo))) return;
    if (JSON.stringify(antes ?? null).includes('[REDACTED]')) return;
    if (campo === 'valorFrete') {
      next.naoCobraFrete = antes !== null && Number(antes) === 0;
      next.valorFrete = next.naoCobraFrete ? '' : text(antes);
    } else if (campo === 'dataPagamento') {
      next.dataPagamento = text(antes).slice(0, 10);
    } else if (Array.isArray(form[campo])) {
      // Lista vazia é válida em anexos/parcelas, mas não em itens.
      if (campo === 'itens' && !antes?.length) return;
      next[campo] = antes || [];
    } else if (typeof form[campo] === 'boolean') {
      next[campo] = !!antes;
    } else {
      next[campo] = text(antes);
    }
  });
  return next;
};

// `campos` do erro DADOS_INVALIDOS -> { campo: mensagem }
export const fieldErrors = campos => {
  if (!campos) return {};
  const list = Array.isArray(campos)
    ? campos
    : Object.entries(campos).map(([campo, mensagem]) => ({ campo, mensagem }));
  return Object.fromEntries(
    list.map(item => {
      if (typeof item === 'string') return [item, ''];
      const campo = [item.campo ?? item.path].flat().join('.');
      const mensagem = [item.mensagem ?? item.message].flat().join(', ');
      return [campo, mensagem];
    })
  );
};
