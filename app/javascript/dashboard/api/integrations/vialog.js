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
}

export default new VialogAPI();
