<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import Input from 'dashboard/components-next/input/Input.vue';

const props = defineProps({
  // async termo => [{ id, titulo, detalhe, ...dados }]
  search: { type: Function, required: true },
  placeholder: { type: String, default: '' },
  label: { type: String, default: '' },
});
const emit = defineEmits(['select']);

const { t } = useI18n();
const query = ref('');
const results = ref([]);
const state = ref('');

const run = useDebounceFn(async () => {
  const term = query.value.trim();
  if (term.length < 2) return;
  try {
    const found = await props.search(term);
    if (term !== query.value.trim()) return;
    results.value = found;
    state.value = found.length ? '' : t('VIALOG.EDIT.NO_RESULTS');
  } catch (e) {
    state.value = e?.response?.data?.error || t('VIALOG.ERROR');
  }
}, 300);

const onInput = () => {
  results.value = [];
  state.value = query.value.trim().length < 2 ? '' : t('VIALOG.LOADING');
  run();
};

const select = item => {
  query.value = '';
  results.value = [];
  emit('select', item);
};
</script>

<template>
  <div class="flex flex-col gap-1">
    <Input
      v-model="query"
      size="sm"
      :label="label"
      :placeholder="placeholder"
      autocomplete="off"
      @input="onInput"
    />
    <p v-if="state" class="mb-0 text-xs text-n-slate-11">{{ state }}</p>
    <ul
      v-if="results.length"
      class="overflow-y-auto border rounded-lg max-h-40 border-n-weak bg-n-solid-2"
    >
      <li v-for="item in results" :key="item.id">
        <button
          type="button"
          class="flex flex-col w-full px-3 py-1.5 text-start hover:bg-n-alpha-2"
          @click="select(item)"
        >
          <span class="text-sm text-n-slate-12">{{ item.titulo }}</span>
          <span v-if="item.detalhe" class="text-xs text-n-slate-11">
            {{ item.detalhe }}
          </span>
        </button>
      </li>
    </ul>
  </div>
</template>
