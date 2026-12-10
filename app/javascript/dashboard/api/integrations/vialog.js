/* global axios */

import ApiClient from '../ApiClient';

class VialogAPI extends ApiClient {
  constructor() {
    super('integrations/vialog', { accountScoped: true });
  }

  getEncomendas(conversationId, pagina = 1) {
    return axios.get(`${this.url}/encomendas`, {
      params: { conversation_id: conversationId, pagina },
    });
  }

  read(conversationId, path, params = {}) {
    return axios.get(`${this.url}/${path}`, {
      params: { conversation_id: conversationId, ...params },
    });
  }

  getVinculo(conversationId) {
    return this.read(conversationId, 'vinculo');
  }

  createVinculo(conversationId) {
    return axios.post(`${this.url}/vinculo`, {
      conversation_id: conversationId,
    });
  }

  getOpcoes(conversationId) {
    return this.read(conversationId, 'opcoes');
  }

  getViagens(conversationId, linhaId) {
    return this.read(conversationId, 'viagens', { linhaId });
  }

  searchClientes(conversationId, q) {
    return this.read(conversationId, 'clientes', { q });
  }

  searchCtes(conversationId, q) {
    return this.read(conversationId, 'ctes', { q });
  }

  getEncomenda(conversationId, codigo) {
    return this.read(conversationId, `encomendas/${codigo}`);
  }

  getHistorico(conversationId, codigo) {
    return this.read(conversationId, `encomendas/${codigo}/historico`);
  }

  updateEncomenda(conversationId, codigo, body) {
    return axios.patch(`${this.url}/encomendas/${codigo}`, {
      conversation_id: conversationId,
      ...body,
    });
  }

  updateStatus(conversationId, codigo, body) {
    return axios.patch(`${this.url}/encomendas/${codigo}/status`, {
      conversation_id: conversationId,
      ...body,
    });
  }

  uploadAnexo(conversationId, codigo, file) {
    const body = new FormData();
    body.append('conversation_id', conversationId);
    body.append('file', file);
    return axios.post(`${this.url}/encomendas/${codigo}/anexos`, body);
  }
}

export default new VialogAPI();
