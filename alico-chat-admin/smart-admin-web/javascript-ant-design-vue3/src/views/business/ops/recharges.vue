<template>
  <div class="soul-ops-page">
    <APageHeader title="模拟充值记录" subtitle="仅展示本地模拟订单，未发生实际支付。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="100" />
    <a-alert message="仅展示本地模拟订单，未发生实际支付。" style="margin-bottom:12px" />
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="流水号" data-index="id" />
        <a-table-column title="时间" data-index="stamp" />
        <a-table-column title="用户 ID" data-index="uid" />
        <a-table-column title="模拟方式">
          <template #default="{ record }">{{ channels[record.channel] || record.channel }}</template>
        </a-table-column>
        <a-table-column title="模拟金额（元）" data-index="yuan" />
        <a-table-column title="到账金币" data-index="amount" />
      </ADataTable>
  </div>
</template>
<script setup>
import { computed, onMounted } from 'vue';
import { APageHeader, AListCapNotice, ADataTable } from '/@/components/soul';
import { useLocalShopSummary, channels } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
const rows = computed(() => data.value.recharges || []);
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
</style>
