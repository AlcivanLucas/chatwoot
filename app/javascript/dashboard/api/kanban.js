import axios from 'axios';
import ApiClient from './ApiClient';

class KanbanAPI extends ApiClient {
  constructor() {
    super('kanban', { accountScoped: true });
  }

  board(params) {
    return axios.get(this.url, { params });
  }

  move(conversationId, stageId) {
    return axios.post(`${this.url}/move`, {
      conversation_id: conversationId,
      stage_id: stageId,
    });
  }

  updateCard(id, data) {
    return axios.patch(`${this.url}/cards/${id}`, data);
  }

  createCard(data) {
    return axios.post(`${this.url}/cards`, data);
  }
}

class KanbanStagesAPI extends ApiClient {
  constructor() {
    super('kanban_stages', { accountScoped: true });
  }
}

export const kanbanStages = new KanbanStagesAPI();
export default new KanbanAPI();
