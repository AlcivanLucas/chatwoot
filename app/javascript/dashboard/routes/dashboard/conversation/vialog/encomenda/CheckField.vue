<script setup>
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';

defineProps({
  label: { type: String, required: true },
});

const model = defineModel({ type: Boolean, default: false });
</script>

<template>
  <label class="flex items-center gap-2 mb-0 text-sm text-n-slate-12">
    <Checkbox v-model="model" />
    {{ label }}
  </label>
</template>
