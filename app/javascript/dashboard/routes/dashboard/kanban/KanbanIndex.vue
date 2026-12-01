<script setup>
import { ref, onMounted } from 'vue';
import { useRouter } from 'vue-router';
import Draggable from 'vuedraggable';
import KanbanAPI from 'dashboard/api/kanban';

const router = useRouter();
const stages = ref([]);
const loading = ref(true);

const load = async () => {
  try {
    const { data } = await KanbanAPI.get();
    stages.value = data.payload;
  } finally {
    loading.value = false;
  }
};

// vuedraggable emite {added|removed} por coluna; só o 'added' chama a API.
const onChange = async (stage, { added, removed }) => {
  if (removed) stage.total -= 1;
  if (!added) return;
  stage.total += 1;
  try {
    await KanbanAPI.move(added.element.id, stage.id);
  } catch (e) {
    load(); // desfaz a mudança visual se a API falhar
  }
};

const openConversation = card =>
  router.push({
    name: 'inbox_conversation',
    params: { conversation_id: card.id },
  });

onMounted(load);
</script>

<template>
  <div class="flex flex-col w-full h-full bg-n-surface-1">
    <header class="px-6 py-4 text-lg font-medium text-n-slate-12">
      Kanban
    </header>
    <div v-if="loading" class="px-6 text-n-slate-11">Carregando...</div>
    <div v-else class="flex flex-1 gap-3 px-6 pb-4 overflow-x-auto">
      <section
        v-for="stage in stages"
        :key="stage.id"
        class="flex flex-col w-72 shrink-0 rounded-lg bg-n-alpha-1"
      >
        <h3
          class="flex items-center justify-between px-3 py-2 text-sm font-medium text-white rounded-t-lg"
          :style="{ backgroundColor: stage.color }"
        >
          <span>{{ stage.name }}</span>
          <span class="opacity-80">{{ stage.total }}</span>
        </h3>
        <Draggable
          v-model="stage.cards"
          group="kanban"
          item-key="id"
          class="flex flex-col flex-1 gap-2 p-2 overflow-y-auto min-h-24"
          @change="onChange(stage, $event)"
        >
          <template #item="{ element: card }">
            <article
              class="p-3 rounded-lg shadow-sm cursor-pointer bg-n-surface-2 hover:bg-n-alpha-2"
              @click="openConversation(card)"
            >
              <div class="flex items-center gap-2">
                <img
                  v-if="card.contact_thumbnail"
                  :src="card.contact_thumbnail"
                  class="rounded-full size-6"
                />
                <span class="text-sm font-medium truncate text-n-slate-12">
                  {{ card.contact_name || `#${card.id}` }}
                </span>
              </div>
              <div class="mt-1 text-xs text-n-slate-11">
                {{ card.inbox_name }}
                <span v-if="card.assignee_name">· {{ card.assignee_name }}</span>
              </div>
            </article>
          </template>
        </Draggable>
      </section>
    </div>
  </div>
</template>
