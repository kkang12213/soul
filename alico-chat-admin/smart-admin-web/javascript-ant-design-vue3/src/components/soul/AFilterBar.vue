<template>
  <div class="a-filter-bar">
    <slot />
    <a-space wrap>
      <a-button v-if="showQuery" type="primary" @click="$emit('query')">查询</a-button>
      <a-button v-if="showReset" @click="$emit('reset')">重置</a-button>
      <slot name="actions" />
    </a-space>
  </div>
</template>
<script setup>
defineProps({
  showQuery: { type: Boolean, default: false },
  showReset: { type: Boolean, default: true },
});
defineEmits(['query', 'reset']);
</script>
<style scoped>
.a-filter-bar {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  align-items: center;
  margin-bottom: 12px;
  padding: 12px 14px;
  background: #fff;
  border: 1px solid #f0eef4;
  border-radius: 14px;
}
</style>
