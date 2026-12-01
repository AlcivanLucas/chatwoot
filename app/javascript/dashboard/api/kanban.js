import axios from 'axios';
import ApiClient from './ApiClient';

class KanbanAPI extends ApiClient {
  constructor() {
    super('kanban', { accountScoped: true });
  }

  move(conversationId, stageId) {
    return axios.post(`${this.url}/move`, {
      conversation_id: conversationId,
      stage_id: stageId,
    });
  }
}

export default new KanbanAPI();
