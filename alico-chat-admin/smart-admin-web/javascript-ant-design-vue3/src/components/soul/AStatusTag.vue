<template>
  <a-tag :color="color">{{ label }}</a-tag>
</template>
<script setup>
import { computed } from 'vue';

const props = defineProps({
  status: { type: [String, Number, Boolean], default: '' },
  map: { type: Object, default: () => ({}) },
  fallback: { type: String, default: 'default' },
});

const entry = computed(() => {
  const key = String(props.status);
  return props.map[key] || props.map[props.status] || { color: props.fallback, label: key };
});
const color = computed(() => entry.value.color || props.fallback);
const label = computed(() => entry.value.label || String(props.status));
</script>
