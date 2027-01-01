<template>
  <div class="a-page-header">
    <div class="a-page-header-main">
      <div class="a-page-header-title">{{ title }}</div>
      <div v-if="subtitle" class="a-page-header-sub">{{ subtitle }}</div>
    </div>
    <div class="a-page-header-extra">
      <slot name="extra" />
    </div>
  </div>
</template>
<script setup>
defineProps({
  title: { type: String, required: true },
  subtitle: { type: String, default: '' },
});
</script>
<style scoped>
.a-page-header {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 16px;
}
.a-page-header-title {
  font-size: 20px;
  font-weight: 700;
  color: #1f1b2d;
}
.a-page-header-sub {
  margin-top: 4px;
  color: #8a8699;
  font-size: 13px;
}
.a-page-header-extra {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}
</style>
