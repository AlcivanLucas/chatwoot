<script setup>
import { ref, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import Draggable from 'vuedraggable';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import LeadRoutingRules from '../components/LeadRoutingRules.vue';
import { apiError } from 'dashboard/api/kanban';
import { money } from '../helpers';

const { t } = useI18n();
const store = useStore();
const { isAdmin } = useAdmin();
const pipelines = useMapGetter('kanbanPipelines/getPipelines');

// Cópia local para o vuedraggable; o store é a fonte da verdade.
const list = ref([]);
watch(
  pipelines,
  value => {
    list.value = [...value];
  },
  { immediate: true }
);

const newName = ref('');
const newDialogRef = ref(null);
const editingId = ref(null);
const editName = ref('');

const attempt = async (action, payload) => {
  try {
    return await store.dispatch(`kanbanPipelines/${action}`, payload);
  } catch (e) {
    useAlert(apiError(e, t('KANBAN.SAVE_ERROR')));
    return null;
  }
};

// Botão sempre ativo: abre uma janela pedindo o nome (antes o botão ficava
// desabilitado até digitar no campo, e parecia quebrado).
const openNew = () => {
  newName.value = '';
  newDialogRef.value?.open();
};
const create = async () => {
  const name = newName.value.trim();
  if (!name) return;
  if (await attempt('create', name)) newDialogRef.value?.close();
};

const startEdit = pipeline => {
  editingId.value = pipeline.id;
  editName.value = pipeline.name;
};
const saveEdit = async () => {
  const name = editName.value.trim();
  if (name) await attempt('update', { id: editingId.value, name });
  editingId.value = null;
};

const remove = pipeline => {
  if (
    // eslint-disable-next-line no-alert
    !window.confirm(
      t('KANBAN.DELETE_PIPELINE_CONFIRM', { name: pipeline.name })
    )
  )
    return;
  attempt('delete', pipeline.id);
};

const onReorder = () => {
  const ids = list.value.map(p => p.id);
  if (ids.join() !== pipelines.value.map(p => p.id).join()) {
    attempt('reorder', ids);
  }
};

const sortedStages = pipeline =>
  [...(pipeline.stages || [])].sort((a, b) => a.position - b.position);

onMounted(() => store.dispatch('kanbanPipelines/get'));
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-background">
    <header
      class="flex flex-wrap items-center gap-3 px-5 py-3 border-b border-n-weak"
    >
      <div class="flex items-center gap-2 mr-auto">
        <span class="i-lucide-kanban size-4 text-n-slate-11" />
        <h1 class="mb-0 text-base font-medium text-n-slate-12">
          {{ t('SIDEBAR.KANBAN') }}
        </h1>
      </div>
      <Button
        v-if="isAdmin"
        size="sm"
        icon="i-lucide-plus"
        :label="t('KANBAN.NEW_PIPELINE')"
        @click="openNew"
      />
    </header>

    <p v-if="!list.length" class="p-6 text-sm text-n-slate-11">
      {{ t('KANBAN.EMPTY_PIPELINES') }}
    </p>

    <Draggable
      v-model="list"
      item-key="id"
      handle=".drag-handle"
      :disabled="!isAdmin"
      :animation="150"
      ghost-class="opacity-40"
      class="grid gap-3 p-5 grid-cols-[repeat(auto-fill,minmax(18rem,1fr))]"
      @end="onReorder"
    >
      <template #item="{ element: pipeline }">
        <article
          class="flex flex-col gap-3 p-4 border rounded-xl bg-n-solid-2 border-n-weak"
        >
          <div class="flex items-center gap-2">
            <span
              v-if="isAdmin"
              class="i-lucide-grip-vertical size-4 text-n-slate-10 cursor-grab drag-handle"
              :title="t('KANBAN.DRAG_TO_REORDER')"
            />
            <form
              v-if="editingId === pipeline.id"
              class="flex flex-1 gap-2"
              @submit.prevent="saveEdit"
            >
              <Input v-model="editName" size="sm" autofocus class="flex-1" />
              <Button type="submit" size="sm" :label="t('KANBAN.SAVE')" />
            </form>
            <router-link
              v-else
              :to="{
                name: 'kanban_pipeline',
                params: { pipelineId: pipeline.id },
              }"
              class="flex-1 text-sm font-medium truncate text-n-blue-11 hover:underline"
            >
              {{ pipeline.name }}
            </router-link>
            <template v-if="isAdmin && editingId !== pipeline.id">
              <Button
                variant="ghost"
                color="slate"
                size="xs"
                icon="i-lucide-pencil"
                :title="t('KANBAN.RENAME')"
                @click="startEdit(pipeline)"
              />
              <Button
                variant="ghost"
                color="ruby"
                size="xs"
                icon="i-lucide-trash-2"
                :title="t('KANBAN.DELETE')"
                :disabled="list.length === 1"
                @click="remove(pipeline)"
              />
            </template>
          </div>

          <p class="mb-0 text-sm text-n-slate-12">
            {{
              t('KANBAN.LEADS_TOTAL', {
                count: pipeline.leads_count || 0,
                value: money(pipeline.total_value),
              })
            }}
          </p>

          <div class="flex flex-wrap gap-1.5">
            <span
              v-for="stage in sortedStages(pipeline)"
              :key="stage.id"
              class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs rounded bg-n-alpha-2 text-n-slate-11"
            >
              <span
                class="rounded-full size-2"
                :style="{ backgroundColor: stage.color }"
              />
              {{ stage.name }}
            </span>
          </div>
        </article>
      </template>
    </Draggable>
    <LeadRoutingRules v-if="isAdmin && list.length" :pipelines="list" />
    <Dialog
      ref="newDialogRef"
      :title="t('KANBAN.NEW_PIPELINE')"
      :confirm-button-label="t('KANBAN.SAVE')"
      :disable-confirm-button="!newName.trim()"
      @confirm="create"
    >
      <form @submit.prevent="create">
        <Input
          v-model="newName"
          :label="t('KANBAN.NEW_PIPELINE_PLACEHOLDER')"
          :placeholder="t('KANBAN.NEW_PIPELINE_PLACEHOLDER')"
          autofocus
        />
      </form>
    </Dialog>
  </div>
</template>
