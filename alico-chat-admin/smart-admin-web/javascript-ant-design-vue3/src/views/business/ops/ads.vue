<template>
  <div class="soul-ops-page">
    <APageHeader title="广告管理" subtitle="各计划独立保存，广告位开关即时生效。">
      <template #extra>
        <a-space>
          <a-button @click="refreshReport">刷新统计</a-button>
          <a-button type="primary" @click="$router.push('/ops/ad-report')">查看广告报表</a-button>
          <a-button :loading="loading" @click="load">刷新</a-button>
        </a-space>
      </template>
    </APageHeader>
    <a-alert
      style="margin-bottom:12px"
      message="时间按浏览器本地时区选择，日限按北京时间每天每账号每计划计算，0 不限。权重越大越容易被选中。同一计划换图后累计不拆素材版本。"
    />
    <AFilterBar :show-query="false" :show-reset="false">
      <a-button v-for="(name, slot) in placements" :key="slot" @click="addPlan(slot)">新增{{ name }}</a-button>
    </AFilterBar>
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <a-spin :spinning="loading">
      <AAdPlanCard
        v-for="ad in data.ads || []"
        :key="ad.slot + '-' + ad.pos"
        :ad="ad"
        :preview-src="photos[ad.media] || ''"
        @save="saveAd"
        @toggle="toggleAd"
        @choose="(a, file) => chooseAd(a, file)"
        @preview="preview"
      />
      <a-empty v-if="!(data.ads || []).length" description="暂无广告计划" />
    </a-spin>
  </div>
</template>
<script setup>
import { onMounted } from 'vue';
import { APageHeader, AFilterBar, AAdPlanCard } from '/@/components/soul';
import { useLocalShopSummary, placements } from './use-local-shop';
const { data, photos, loading, error, load, preview, chooseAd, addPlan, refreshReport, saveAd, toggleAd } = useLocalShopSummary();
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
.soul-metrics { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; margin-bottom:12px; }
.soul-metric { background:#fff; border:1px solid #eeeaf5; border-radius:14px; padding:14px 16px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
.soul-metric .lbl { color:#8a8699; font-size:12px; }
.soul-metric .num { font-size:28px; font-weight:700; color:#1f1b2d; line-height:1.2; margin-top:4px; }
.soul-metric.warn .num { color:#f5a524; }
.soul-metric.ok .num { color:#3bb273; }
</style>
