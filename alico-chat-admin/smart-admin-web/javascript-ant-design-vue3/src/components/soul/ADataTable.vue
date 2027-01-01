<template>
  <a-card class="a-data-table soul-table-card" :bordered="false">
    <a-spin :spinning="loading">
      <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom: 12px" />
      <a-empty v-if="!loading && !error && (!dataSource || dataSource.length === 0)" :description="emptyText" />
      <a-table
        v-else
        :row-key="rowKey"
        v-bind="columns ? { columns } : {}"
        :data-source="dataSource"
        :pagination="pagination"
        :loading="false"
      >
        <slot />
        <template v-if="$slots.bodyCell" #bodyCell="slotData">
          <slot name="bodyCell" v-bind="slotData || {}" />
        </template>
      </a-table>
    </a-spin>
  </a-card>
</template>
<script setup>
defineProps({
  columns: { type: Array, default: null },
  dataSource: { type: Array, default: () => [] },
  rowKey: { type: [String, Function], default: 'id' },
  loading: { type: Boolean, default: false },
  error: { type: String, default: '' },
  emptyText: { type: String, default: '暂无数据' },
  pagination: { type: [Boolean, Object], default: false },
});
</script>
<style scoped>
.soul-table-card {
  background: #fff;
  border-radius: 14px;
  box-shadow: 0 1px 2px rgba(20, 19, 26, 0.04);
}
:deep(.ant-table-thead > tr > th) {
  background: #f7f5fb !important;
  color: #5d596b;
  font-weight: 600;
}
</style>
