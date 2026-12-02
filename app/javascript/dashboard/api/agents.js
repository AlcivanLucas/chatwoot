/* global axios */

import ApiClient from './ApiClient';

class Agents extends ApiClient {
  constructor() {
    super('agents', { accountScoped: true });
  }

  inviteLink(id, { afterCreate = false } = {}) {
    return axios.post(`${this.url}/${id}/invite_link`, {
      after_create: afterCreate || undefined,
    });
  }

  bulkInvite({ emails }) {
    return axios.post(`${this.url}/bulk_create`, {
      emails,
    });
  }
}

export default new Agents();
