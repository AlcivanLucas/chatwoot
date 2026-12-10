<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import { leadRoutingRulesAPI, apiError } from 'dashboard/api/kanban';

// Regras de entrada com o ViaLog: valem antes da rota do canal (Canais do
// funil). Só aparece com o app ViaLog ativo; só administradores.
const props = defineProps({
  pipelines: { type: Array, required: true },
});

const { t } = useI18n();
const inboxes = useMapGetter('inboxes/getInboxes');
const rules = ref([]);
const vialogEnabled = ref(false);

// Selects nativos trabalham com string; '' no canal = qualquer canal.
const toForm = rule => ({
  ...rule,
  inbox_id: rule.inbox_id ?? '',
  vialog_customer: String(rule.vialog_customer),
});

const inboxOptions = computed(() => [
  { value: '', label: t('KANBAN.ROUTING.ANY_INBOX') },
  ...inboxes.value.map(i => ({ value: i.id, label: i.name })),
]);
const vialogOptions = computed(() => [
  { value: 'true', label: t('KANBAN.ROUTING.VIALOG_YES') },
  { value: 'false', label: t('KANBAN.ROUTING.VIALOG_NO') },
]);
// Etapas de entrada possíveis: as abertas, agrupadas por funil.
const stageGroups = computed(() =>
  props.pipelines
    .map(pipeline => ({
      label: pipeline.name,
      options: (pipeline.stages || [])
        .filter(stage => stage.kind === 'open')
        .map(stage => ({ value: stage.id, label: stage.name })),
    }))
    .filter(group => group.options.length)
);
const firstStageId = computed(() => stageGroups.value[0]?.options[0]?.value);

const attempt = async request => {
  try {
    return await request();
  } catch (e) {
    useAlert(apiError(e, t('KANBAN.SAVE_ERROR')));
    return null;
  }
};

const load = async () => {
  const response = await attempt(() => leadRoutingRulesAPI.get());
  if (!response) return;
  rules.value = response.data.payload.map(toForm);
  vialogEnabled.value = response.data.vialog_enabled;
};

const add = async () => {
  const response = await attempt(() =>
    leadRoutingRulesAPI.create({
      rule: { stage_id: firstStageId.value, vialog_customer: true },
    })
  );
  if (response) rules.value.push(toForm(response.data));
};

const save = async (rule, field) => {
  const response = await attempt(() =>
    leadRoutingRulesAPI.update(rule.id, { rule: { [field]: rule[field] } })
  );
  if (!response) await load();
};

const remove = async rule => {
  // eslint-disable-next-line no-alert
  if (!window.confirm(t('KANBAN.ROUTING.DELETE_CONFIRM'))) return;
  if (await attempt(() => leadRoutingRulesAPI.delete(rule.id))) {
    rules.value = rules.value.filter(r => r.id !== rule.id);
  }
};

const move = async (index, delta) => {
  const list = [...rules.value];
  [list[index], list[index + delta]] = [list[index + delta], list[index]];
  rules.value = list;
  const ids = list.map(r => r.id);
  if (!(await attempt(() => leadRoutingRulesAPI.reorder(ids)))) await load();
};

// Apagar funil ou etapa apaga as regras dela: recarrega quando as etapas mudam.
watch(
  () =>
    props.pipelines.flatMap(p => (p.stages || []).map(s => s.id)).join(),
  load,
  { immediate: true }
);
</script>

<template>
  <section
    v-if="vialogEnabled || rules.length"
    class="flex flex-col gap-3 px-5 pb-6"
  >
    <div>
      <h2 class="mb-1 text-sm font-medium text-n-slate-12">
        {{ t('KANBAN.ROUTING.TITLE') }}
      </h2>
      <p class="mb-0 text-sm text-n-slate-11">
        {{ t('KANBAN.ROUTING.DESCRIPTION') }}
      </p>
    </div>

    <p v-if="!rules.length" class="mb-0 text-sm text-n-slate-10">
      {{ t('KANBAN.ROUTING.EMPTY') }}
    </p>

    <div
      v-for="(rule, index) in rules"
      :key="rule.id"
      class="flex flex-wrap items-center gap-2 p-3 border rounded-xl bg-n-solid-2 border-n-weak"
    >
      <span class="w-5 text-xs font-medium text-n-slate-10">
        {{ index + 1 }}.
      </span>
      <span class="text-sm text-n-slate-11">
        {{ t('KANBAN.ROUTING.IF_CONTACT') }}
      </span>
      <Select
        v-model="rule.vialog_customer"
        :options="vialogOptions"
        :aria-label="t('KANBAN.ROUTING.IF_CONTACT')"
        @update:model-value="save(rule, 'vialog_customer')"
      />
      <span class="text-sm text-n-slate-11">
        {{ t('KANBAN.ROUTING.FROM_INBOX') }}
      </span>
      <Select
        v-model="rule.inbox_id"
        :options="inboxOptions"
        :aria-label="t('KANBAN.ROUTING.FROM_INBOX')"
        @update:model-value="save(rule, 'inbox_id')"
      />
      <span class="text-sm text-n-slate-11">
        {{ t('KANBAN.ROUTING.SEND_TO') }}
      </span>
      <Select
        v-model="rule.stage_id"
        :groups="stageGroups"
        :aria-label="t('KANBAN.ROUTING.SEND_TO')"
        @update:model-value="save(rule, 'stage_id')"
      />
      <div class="flex gap-1 ml-auto">
        <Button
          variant="ghost"
          color="slate"
          size="xs"
          icon="i-lucide-arrow-up"
          :title="t('KANBAN.ROUTING.MOVE_UP')"
          :disabled="index === 0"
          @click="move(index, -1)"
        />
        <Button
          variant="ghost"
          color="slate"
          size="xs"
          icon="i-lucide-arrow-down"
          :title="t('KANBAN.ROUTING.MOVE_DOWN')"
          :disabled="index === rules.length - 1"
          @click="move(index, 1)"
        />
        <Button
          variant="ghost"
          color="ruby"
          size="xs"
          icon="i-lucide-trash-2"
          :title="t('KANBAN.DELETE')"
          @click="remove(rule)"
        />
      </div>
    </div>

    <div>
      <Button
        size="sm"
        variant="faded"
        color="slate"
        icon="i-lucide-plus"
        :label="t('KANBAN.ROUTING.ADD')"
        :disabled="!firstStageId"
        @click="add"
      />
    </div>
  </section>
</template>
