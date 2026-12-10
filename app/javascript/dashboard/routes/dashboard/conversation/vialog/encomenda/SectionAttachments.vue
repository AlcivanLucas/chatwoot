<script setup>
import { ref, onMounted, onUnmounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  error: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
});

const MAX_FILES = 5;
const MAX_SIZE = 10 * 1024 * 1024;
const TYPES = [
  'image/jpeg',
  'image/png',
  'image/webp',
  'image/gif',
  'application/pdf',
];

const form = defineModel('form', { type: Object, required: true });
// Arquivos escolhidos; só são enviados ao salvar.
const files = defineModel('files', { type: Array, required: true });
const { t } = useI18n();
const input = ref(null);

const dragging = ref(false);

const addFiles = list => {
  if (props.disabled) return;
  const chosen = Array.from(list);
  const accepted = chosen.filter(
    file => TYPES.includes(file.type) && file.size <= MAX_SIZE
  );
  // O limite conta os anexos que a encomenda já tem.
  const room = Math.max(0, MAX_FILES - form.value.anexos.length);
  const next = [...files.value, ...accepted].slice(0, room);
  if (next.length < files.value.length + chosen.length) {
    useAlert(t('VIALOG.EDIT.ATTACHMENT_LIMIT'));
  }
  files.value = next;
};

const onPick = event => {
  addFiles(event.target.files);
  event.target.value = '';
};

const onDrop = event => {
  dragging.value = false;
  addFiles(event.dataTransfer.files);
};

// Colar funciona em qualquer ponto do modal; texto colado em campo segue normal.
const onPaste = event => {
  const { files: pasted, types } = event.clipboardData;
  const typing = event.target.matches?.('input, textarea');
  if (!pasted.length || (typing && types.includes('text/plain'))) return;
  event.preventDefault();
  addFiles(pasted);
};

// Soltar fora da área não pode fazer o navegador abrir o arquivo e perder o form.
const keepPage = event => {
  if (event.dataTransfer?.types.includes('Files')) event.preventDefault();
};

onMounted(() => {
  document.addEventListener('paste', onPaste);
  document.addEventListener('dragover', keepPage);
  document.addEventListener('drop', keepPage);
});

onUnmounted(() => {
  document.removeEventListener('paste', onPaste);
  document.removeEventListener('dragover', keepPage);
  document.removeEventListener('drop', keepPage);
});
</script>

<template>
  <section class="flex flex-col items-start gap-2">
    <h4 class="text-sm font-medium text-n-slate-12">
      {{ t('VIALOG.EDIT.ATTACHMENTS') }}
    </h4>
    <div
      v-for="(url, index) in form.anexos"
      :key="url"
      class="flex items-center gap-2 text-sm"
    >
      <a
        :href="url"
        target="_blank"
        rel="noopener noreferrer"
        class="text-n-blue-11"
      >
        {{ t('VIALOG.EDIT.ATTACHMENT', { number: index + 1 }) }}
      </a>
      <Button
        link
        xs
        ruby
        type="button"
        :label="t('VIALOG.EDIT.REMOVE')"
        @click="form.anexos.splice(index, 1)"
      />
    </div>
    <div
      v-for="(file, index) in files"
      :key="`${file.name}-${index}`"
      class="flex items-center gap-2 text-sm"
    >
      <span class="text-n-slate-12">{{ file.name }}</span>
      <Button
        link
        xs
        ruby
        type="button"
        :label="t('VIALOG.EDIT.REMOVE')"
        @click="files = files.filter((_, i) => i !== index)"
      />
    </div>
    <input
      ref="input"
      type="file"
      class="hidden"
      multiple
      :accept="TYPES.join(',')"
      @change="onPick"
    />
    <button
      type="button"
      data-test="dropzone"
      class="flex flex-col items-center w-full gap-1 px-4 py-6 text-sm border border-dashed rounded-lg text-n-slate-11 disabled:cursor-not-allowed"
      :class="dragging ? 'border-n-brand bg-n-alpha-2' : 'border-n-strong'"
      :disabled="disabled"
      @click="input.click()"
      @dragover.prevent="dragging = true"
      @dragleave="dragging = false"
      @drop.prevent="onDrop"
    >
      <span class="i-lucide-upload size-5 pointer-events-none" />
      <span class="pointer-events-none">{{ t('VIALOG.EDIT.DROP_HINT') }}</span>
    </button>
    <p v-if="error" class="mb-0 text-xs text-n-ruby-11">{{ error }}</p>
  </section>
</template>
