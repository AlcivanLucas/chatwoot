/* global axios */
/* eslint-disable max-classes-per-file */
// Usa o axios global (com token); `import axios from 'axios'` dá 401.
import ApiClient from './ApiClient';

class KanbanPipelinesAPI extends ApiClient {
  constructor() {
    super('kanban_pipelines', { accountScoped: true });
  }

  board(id, params) {
    return axios.get(`${this.url}/${id}/board`, { params });
  }

  reorder(ids) {
    return axios.post(`${this.url}/reorder`, { ids });
  }

  createStage(pipelineId, stage) {
    return axios.post(`${this.url}/${pipelineId}/stages`, { stage });
  }

  updateStage(pipelineId, id, stage) {
    return axios.patch(`${this.url}/${pipelineId}/stages/${id}`, { stage });
  }

  deleteStage(pipelineId, id) {
    return axios.delete(`${this.url}/${pipelineId}/stages/${id}`);
  }

  reorderStages(pipelineId, ids) {
    return axios.post(`${this.url}/${pipelineId}/stages/reorder`, { ids });
  }
}

class LeadsAPI extends ApiClient {
  constructor() {
    super('leads', { accountScoped: true });
  }

  // params: { contact_id } | { customer_id } | { conversation_id }
  get(params) {
    return axios.get(this.url, { params });
  }

  move(id, stageId, position) {
    return axios.post(`${this.url}/${id}/move`, {
      stage_id: stageId,
      position,
    });
  }
}

class CustomersAPI extends ApiClient {
  constructor() {
    super('customers', { accountScoped: true });
  }

  get(params) {
    return axios.get(this.url, { params });
  }

  linkContact(id, contactId) {
    return axios.post(`${this.url}/${id}/contacts`, { contact_id: contactId });
  }

  unlinkContact(id, contactId) {
    return axios.delete(`${this.url}/${id}/contacts/${contactId}`);
  }
}

export const kanbanPipelinesAPI = new KanbanPipelinesAPI();
export const leadsAPI = new LeadsAPI();
export const customersAPI = new CustomersAPI();

// Mensagem de erro da API para mostrar no modal/alerta.
export const apiError = (error, fallback) =>
  error?.response?.data?.message ||
  error?.response?.data?.error ||
  [error?.response?.data?.errors].flat().filter(Boolean).join(', ') ||
  fallback;
