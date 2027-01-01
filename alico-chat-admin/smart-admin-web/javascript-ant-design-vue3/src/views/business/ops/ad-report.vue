<template>
  <div class="soul-ops-page">
    <APageHeader title="广告报表" subtitle="按北京时间曝光日归属；无曝光点击率显示 —。">
      <template #extra>
        <a-button @click="$router.push('/ops/ads')">返回广告管理</a-button>
        <a-button :loading="loading" @click="load">刷新计划</a-button>
      </template>
    </APageHeader>
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <AdReport v-if="!loading && !error" :placements="placements" :ads="data.ads || []" />
  </div>
</template>
<script setup>
import { onMounted } from 'vue';
import { APageHeader } from '/@/components/soul';
import AdReport from '/@/views/business/user/ad-report.vue';
import { useLocalShopSummary, placements } from './use-local-shop';
const { data, loading, error, load } = useLocalShopSummary();
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
</style>
