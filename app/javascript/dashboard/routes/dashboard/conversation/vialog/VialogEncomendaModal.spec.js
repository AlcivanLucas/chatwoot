import { flushPromises, mount } from '@vue/test-utils';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import VialogAPI from 'dashboard/api/integrations/vialog';
import VialogEncomendaModal from './VialogEncomendaModal.vue';

vi.mock('dashboard/api/integrations/vialog', () => ({
  default: {
    getEncomenda: vi.fn(),
    getOpcoes: vi.fn(),
    getViagens: vi.fn(),
    getVinculo: vi.fn(),
    updateEncomenda: vi.fn(),
    updateStatus: vi.fn(),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const encomenda = {
  atualizadoEm: '2026-01-01T00:00:00.000Z',
  destinatarioNome: 'Maria',
  linhaId: 'l1',
  cidadeId: 'c1',
  viagemId: 'v1',
  valorFrete: '10',
  volumes: 1,
  tipoEmbalagem: 'CAIXAS',
  statusEntrega: 'AGUARDANDO',
  statusPagamento: 'PENDENTE',
  anexos: [],
  rotulos: { linha: 'Linha 1', viagem: 'Viagem 1' },
};
const list = value => [{ value, label: value }];
const opcoes = {
  linhas: [{ id: 'l1', nome: 'L1', cidadesDesembarque: ['c1'] }],
  cidades: [{ id: 'c1', nome: 'Cidade/CE' }],
  formasPagamento: list('PIX'),
  tiposEmbalagem: list('CAIXAS'),
  statusEntrega: [...list('AGUARDANDO'), ...list('ENTREGUE')],
  statusPagamento: list('PENDENTE'),
  statusParcela: list('PENDENTE'),
  tiposFrete: list('FOB'),
};
const Dialog = {
  template: '<div><slot /><slot name="footer" /></div>',
  methods: { open() {}, close() {} },
};

const render = async permissoes => {
  VialogAPI.getEncomenda.mockResolvedValue({
    data: { encomenda, permissoes },
  });
  const wrapper = mount(VialogEncomendaModal, {
    props: { conversationId: 1, codigo: 10 },
    global: { stubs: { Dialog } },
  });
  await flushPromises();
  return wrapper;
};

const deliver = async wrapper => {
  const select = wrapper
    .findAll('select')
    .find(s => s.find('option[value="ENTREGUE"]').exists());
  await select.setValue('ENTREGUE');
  await wrapper.findAll('button').at(-1).trigger('click');
  await flushPromises();
};

describe('VialogEncomendaModal', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    VialogAPI.getOpcoes.mockResolvedValue({ data: opcoes });
    VialogAPI.getViagens.mockResolvedValue({ data: { itens: [] } });
    VialogAPI.updateEncomenda.mockResolvedValue({ data: {} });
    VialogAPI.updateStatus.mockResolvedValue({ data: {} });
  });

  it('sends only the changed fields', async () => {
    const wrapper = await render({ podeEditar: true, modoCorretor: false });
    await deliver(wrapper);

    expect(VialogAPI.updateEncomenda).toHaveBeenCalledWith(1, 10, {
      dados: { statusEntrega: 'ENTREGUE' },
      atualizadoEm: encomenda.atualizadoEm,
    });
    expect(wrapper.emitted('saved')).toBeTruthy();
  });

  it('uses the status route in broker mode', async () => {
    const wrapper = await render({ podeEditar: true, modoCorretor: true });
    await deliver(wrapper);

    expect(VialogAPI.updateEncomenda).not.toHaveBeenCalled();
    expect(VialogAPI.updateStatus.mock.calls[0][2]).toMatchObject({
      statusEntrega: 'ENTREGUE',
      atualizadoEm: encomenda.atualizadoEm,
    });
  });

  it('asks to connect the account when it is not linked', async () => {
    VialogAPI.getOpcoes.mockRejectedValue({
      response: { data: { code: 'USUARIO_NAO_VINCULADO' } },
    });
    const wrapper = await render({});

    expect(wrapper.find('select').exists()).toBe(false);
    expect(wrapper.find('button').exists()).toBe(true);
    wrapper.unmount();
  });
});
