<template>
  <div class="soul-ops-page">
    <APageHeader title="赠送记录" subtitle="礼物赠送流水。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="100" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="赠送时间" data-index="sent" />
        <a-table-column title="赠送人 ID" data-index="sender" />
        <a-table-column title="收礼人 ID" data-index="recipient" />
        <a-table-column title="礼物" data-index="body" />
        <a-table-column title="金币价值" data-index="price" />
      </ADataTable>
  </div>
</template>
<script setup>
import { computed, onMounted } from 'vue';
import { APageHeader, AListCapNotice, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
const rows = computed(() => data.value.orders || []);
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>
