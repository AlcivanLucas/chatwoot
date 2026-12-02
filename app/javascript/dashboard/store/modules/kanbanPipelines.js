import { kanbanPipelinesAPI } from '../../api/kanban';

// Lista de funis (ordenada por position) usada pelo menu lateral, pela visão
// geral e pelo modal de lead. Depois de cada escrita recarrega a lista, para
// trazer leads_count/total_value/etapas atualizados do servidor.
export default {
  namespaced: true,
  state: { records: [] },
  getters: {
    getPipelines: $state => $state.records,
    getPipeline: $state => id =>
      $state.records.find(p => p.id === Number(id)) || null,
  },
  mutations: {
    SET_PIPELINES($state, records) {
      $state.records = records;
    },
  },
  actions: {
    async get({ commit }) {
      try {
        const { data } = await kanbanPipelinesAPI.get();
        commit('SET_PIPELINES', data.payload || []);
      } catch {
        // menu lateral não deve quebrar se o endpoint falhar
      }
    },
    async create({ dispatch }, name) {
      const { data } = await kanbanPipelinesAPI.create({ pipeline: { name } });
      await dispatch('get');
      return data;
    },
    async update({ dispatch }, { id, name }) {
      await kanbanPipelinesAPI.update(id, { pipeline: { name } });
      await dispatch('get');
    },
    async delete({ dispatch }, id) {
      await kanbanPipelinesAPI.delete(id);
      await dispatch('get');
    },
    async reorder({ commit, state, dispatch }, ids) {
      // otimista: o menu reflete a nova ordem antes da resposta
      commit(
        'SET_PIPELINES',
        ids.map(id => state.records.find(p => p.id === id))
      );
      try {
        await kanbanPipelinesAPI.reorder(ids);
      } finally {
        await dispatch('get');
      }
    },
  },
};
