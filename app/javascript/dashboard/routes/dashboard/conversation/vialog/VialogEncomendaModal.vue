<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import VialogAPI from 'dashboard/api/integrations/vialog';
import SectionPeople from './encomenda/SectionPeople.vue';
import SectionRoute from './encomenda/SectionRoute.vue';
import SectionVolumes from './encomenda/SectionVolumes.vue';
import SectionStatus from './encomenda/SectionStatus.vue';
import SectionExtras from './encomenda/SectionExtras.vue';
import SectionAttachments from './encomenda/SectionAttachments.vue';
import SectionHistory from './encomenda/SectionHistory.vue';
import {
  diffDados,
  fieldErrors,
  restoreValues,
  STATUS_ROUTE_FIELDS,
  statusPayload,
  toForm,
  validate,
} from './encomenda/payload';

const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  codigo: { type: [Number, String], required: true },
});
const emit = defineEmits(['close', 'saved']);

const POLL_MS = 3000;

const { t } = useI18n();
const dialog = ref(null);
// loading | form | unlinked | error
const state = ref('loading');
const loadError = ref('');
const encomenda = ref(null);
const permissoes = ref({});
const opcoes = ref({});
const viagens = ref([]);
const form = ref(null);
const original = ref(null);
const files = ref([]);
const errors = ref({});
const saveError = ref('');
const confirmation = ref('');
const saving = ref(false);
const linkUrl = ref('');
// Troca a cada carga, para as seções recriarem o estado local.
const version = ref(0);
let pollTimer = null;
let closed = false;

const corretor = computed(() => !!permissoes.value.modoCorretor);
const canSave = computed(() => !!permissoes.value.podeEditar);
const sicoobPaid = computed(() => !!encomenda.value?.pagamentoSicoobIntegrado);

const api = (method, ...args) =>
  VialogAPI[method](props.conversationId, ...args).then(({ data }) => data);
const searchCustomers = q => api('searchClientes', q).then(d => d.itens);
const searchCtes = q => api('searchCtes', q).then(d => d.itens);
const loadHistory = () => api('getHistorico', props.codigo).then(d => d.itens);

const stopPolling = () => {
  clearTimeout(pollTimer);
  pollTimer = null;
};

let load;

const poll = () => {
  stopPolling();
  pollTimer = setTimeout(async () => {
    let linked = false;
    try {
      linked = (await api('getVinculo')).vinculado;
    } catch {
      // tenta de novo no próximo ciclo
    }
    if (closed || state.value !== 'unlinked') return;
    if (linked) load();
    else poll();
  }, POLL_MS);
};

const handleLoadError = e => {
  const data = e?.response?.data || {};
  if (data.code === 'USUARIO_NAO_VINCULADO') {
    state.value = 'unlinked';
    poll();
    return;
  }
  loadError.value = data.error || t('VIALOG.ERROR');
  state.value = 'error';
};

load = async () => {
  stopPolling();
  state.value = 'loading';
  try {
    const [detail, options] = await Promise.all([
      api('getEncomenda', props.codigo),
      api('getOpcoes'),
    ]);
    if (closed) return;
    encomenda.value = detail.encomenda;
    permissoes.value = detail.permissoes || {};
    opcoes.value = options;
    original.value = toForm(detail.encomenda);
    form.value = toForm(detail.encomenda);
    files.value = [];
    errors.value = {};
    saveError.value = '';
    confirmation.value = '';
    version.value += 1;
    state.value = 'form';
  } catch (e) {
    if (!closed) handleLoadError(e);
  }
};

watch(
  () => form.value?.linhaId,
  async linhaId => {
    viagens.value = [];
    if (!linhaId || corretor.value) return;
    try {
      const { itens } = await api('getViagens', linhaId);
      if (linhaId === form.value.linhaId) viagens.value = itens;
    } catch (e) {
      useAlert(e?.response?.data?.error || t('VIALOG.ERROR'));
    }
  }
);

// A aba é aberta já no clique, para não ser barrada como pop-up.
const connect = async () => {
  const tab = window.open('', '_blank');
  if (tab) tab.opener = null;
  try {
    const { url } = await api('createVinculo');
    if (!/^https?:\/\//i.test(url)) throw new Error('invalid url');
    linkUrl.value = url;
    if (tab) tab.location.href = url;
  } catch (e) {
    tab?.close();
    useAlert(e?.response?.data?.error || t('VIALOG.ERROR'));
  }
};

const restore = changes => {
  form.value = restoreValues(
    form.value,
    changes,
    corretor.value ? STATUS_ROUTE_FIELDS : null
  );
  useAlert(t('VIALOG.EDIT.RESTORED'));
};

const close = () => dialog.value.close();

const uploadFiles = async () => {
  while (files.value.length) {
    // eslint-disable-next-line no-await-in-loop
    const { url } = await api('uploadAnexo', props.codigo, files.value[0]);
    form.value.anexos.push(url);
    files.value = files.value.slice(1);
  }
};

const send = confirmarConferencia => {
  const { atualizadoEm } = encomenda.value;
  if (corretor.value) {
    return api('updateStatus', props.codigo, {
      ...statusPayload(form.value),
      atualizadoEm,
    });
  }
  return api('updateEncomenda', props.codigo, {
    dados: diffDados(original.value, form.value),
    atualizadoEm,
    ...(confirmarConferencia && { confirmarConferencia: true }),
  });
};

const handleSaveError = e => {
  const data = e?.response?.data || {};
  if (data.code === 'CONFERENCIA_EXIGE_CONFIRMACAO') {
    confirmation.value = data.error || t('VIALOG.EDIT.CONFIRM_CHECK');
  } else if (data.code === 'ENCOMENDA_ALTERADA') {
    useAlert(t('VIALOG.EDIT.CHANGED_ELSEWHERE'));
    load();
  } else if (data.code === 'USUARIO_NAO_VINCULADO') {
    handleLoadError(e);
  } else {
    errors.value = fieldErrors(data.campos);
    const details = Object.entries(errors.value)
      .map(([campo, message]) => [campo, message].filter(Boolean).join(': '))
      .join('; ');
    saveError.value = [data.error || t('VIALOG.EDIT.SAVE_ERROR'), details]
      .filter(Boolean)
      .join(' — ');
  }
};

const save = async (confirmarConferencia = false) => {
  saveError.value = '';
  confirmation.value = '';
  errors.value = Object.fromEntries(
    Object.entries(validate(form.value, { corretor: corretor.value })).map(
      ([field, key]) => [field, t(`VIALOG.EDIT.ERRORS.${key}`)]
    )
  );
  if (Object.keys(errors.value).length) {
    saveError.value = t('VIALOG.EDIT.FIX_FIELDS');
    return;
  }
  if (
    !files.value.length &&
    !Object.keys(diffDados(original.value, form.value)).length
  ) {
    close();
    return;
  }
  saving.value = true;
  try {
    await uploadFiles();
    await send(confirmarConferencia);
    useAlert(t('VIALOG.EDIT.SAVED'));
    emit('saved');
    close();
  } catch (e) {
    handleSaveError(e);
  } finally {
    saving.value = false;
  }
};

// O Dialog é um <form>: Enter num campo não pode salvar sem querer.
const blockEnter = event => {
  if (event.target.tagName === 'INPUT') event.preventDefault();
};

onMounted(() => {
  // Desliga o colar/arrastar da caixa de resposta enquanto o modal está aberto,
  // senão o arquivo iria também para a conversa do cliente.
  emitter.emit(BUS_EVENTS.NEW_CONVERSATION_MODAL, true);
  dialog.value.open();
  load();
});

onUnmounted(() => {
  emitter.emit(BUS_EVENTS.NEW_CONVERSATION_MODAL, false);
  closed = true;
  stopPolling();
});
</script>

<template>
  <Dialog
    ref="dialog"
    width="3xl"
    overflow-y-auto
    disable-close
    :title="t('VIALOG.EDIT.TITLE', { codigo })"
    @close="emit('close')"
  >
    <div class="flex flex-col gap-5" @keydown.enter="blockEnter">
      <p v-if="state === 'loading'" class="mb-0 text-sm text-n-slate-11">
        {{ t('VIALOG.LOADING') }}
      </p>

      <div v-else-if="state === 'error'" class="flex items-center gap-2">
        <span class="text-sm text-n-ruby-11">{{ loadError }}</span>
        <Button
          link
          sm
          type="button"
          :label="t('VIALOG.RETRY')"
          @click="load"
        />
      </div>

      <div
        v-else-if="state === 'unlinked'"
        class="flex flex-col items-start gap-3"
      >
        <p class="mb-0 text-sm text-n-slate-12">
          {{ t('VIALOG.EDIT.CONNECT_NOTICE') }}
        </p>
        <Button
          sm
          type="button"
          icon="i-lucide-link"
          :label="t('VIALOG.EDIT.CONNECT')"
          @click="connect"
        />
        <a
          v-if="linkUrl"
          :href="linkUrl"
          target="_blank"
          rel="noopener noreferrer"
          class="text-xs text-n-blue-11"
        >
          {{ t('VIALOG.EDIT.CONNECT_FALLBACK') }}
        </a>
      </div>

      <div v-else :key="version" class="flex flex-col gap-5">
        <p v-if="corretor" class="mb-0 text-xs text-n-amber-11">
          {{ t('VIALOG.EDIT.BROKER_MODE') }}
        </p>
        <p v-else-if="!canSave" class="mb-0 text-xs text-n-amber-11">
          {{ t('VIALOG.EDIT.READ_ONLY') }}
        </p>

        <fieldset
          :disabled="corretor || !canSave"
          class="flex flex-col min-w-0 gap-5 disabled:opacity-60"
        >
          <SectionPeople
            v-model:form="form"
            :errors="errors"
            :customer-name="encomenda.rotulos?.cliente"
            :search-customers="searchCustomers"
          />
          <SectionRoute
            v-model:form="form"
            :errors="errors"
            :opcoes="opcoes"
            :viagens="viagens"
            :labels="encomenda.rotulos"
            :original="original"
            :locked="sicoobPaid"
          />
          <SectionVolumes
            v-model:form="form"
            :errors="errors"
            :suggestions="opcoes.tiposEmbalagem"
          />
        </fieldset>

        <fieldset :disabled="!canSave" class="flex flex-col min-w-0 gap-5">
          <SectionStatus
            v-model:form="form"
            :errors="errors"
            :opcoes="opcoes"
            :pix="encomenda.pix"
            :locked="sicoobPaid"
            :hide-installments="corretor"
          />
        </fieldset>

        <fieldset
          :disabled="corretor || !canSave"
          class="min-w-0 disabled:opacity-60"
        >
          <SectionExtras
            v-model:form="form"
            :errors="errors"
            :search-ctes="searchCtes"
            :freight-types="opcoes.tiposFrete"
            :locked="sicoobPaid"
          />
        </fieldset>

        <fieldset :disabled="!canSave" class="min-w-0">
          <SectionAttachments
            v-model:form="form"
            v-model:files="files"
            :error="errors.anexos"
            :disabled="!canSave"
          />
        </fieldset>

        <SectionHistory
          :load="loadHistory"
          :can-restore="canSave"
          @restore="restore"
        />
      </div>
    </div>

    <template #footer>
      <div class="flex flex-col gap-2">
        <div
          v-if="confirmation"
          role="alert"
          class="flex flex-col items-start gap-2 p-3 text-sm rounded-lg bg-n-amber-3 text-n-amber-11"
        >
          <span>{{ confirmation }}</span>
          <Button
            sm
            amber
            type="button"
            :label="t('VIALOG.EDIT.CONFIRM_AND_SAVE')"
            :is-loading="saving"
            :disabled="saving"
            @click="save(true)"
          />
        </div>
        <p v-if="saveError" role="alert" class="mb-0 text-sm text-n-ruby-11">
          {{ saveError }}
        </p>
        <div class="flex justify-end gap-2">
          <Button
            slate
            faded
            type="button"
            :label="t('VIALOG.EDIT.CLOSE')"
            :disabled="saving"
            @click="close"
          />
          <Button
            v-if="state === 'form' && canSave"
            type="button"
            :label="t('VIALOG.EDIT.SAVE')"
            :is-loading="saving"
            :disabled="saving"
            @click="save()"
          />
        </div>
      </div>
    </template>
  </Dialog>
</template>
