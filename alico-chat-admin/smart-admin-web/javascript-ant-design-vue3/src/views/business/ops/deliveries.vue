<template>
  <div class="soul-ops-page">
    <APageHeader title="离线推送" subtitle="已发布表示通知服务已接收。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="100" />
    <a-alert message="已发布表示通知服务已接收。在线客户端已经确认的事件不会重复推送。" style="margin-bottom:12px" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="时间" data-index="created" />
        <a-table-column title="接收 ID" data-index="recipient" />
        <a-table-column title="类型">
          <template #default="{ record }">{{ pushTypes[record.kind] || record.kind }}</template>
        </a-table-column>
        <a-table-column title="投递结果">
          <template #default="{ record }">{{ states[record.state] || record.state }}</template>
        </a-table-column>
        <a-table-column title="发布次数" data-index="attempts" />
      </ADataTable>
  </div>
</template>
<script setup>
import { computed, onMounted } from 'vue';
import { APageHeader, AListCapNotice, ADataTable } from '/@/components/soul';
import { useLocalShopSummary, pushTypes, states } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
const rows = computed(() => data.value.deliveries || []);
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>
