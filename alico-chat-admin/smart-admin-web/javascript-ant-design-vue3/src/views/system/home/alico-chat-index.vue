<script setup>
import { onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { getRequest } from '/@/lib/axios.js';
import { useUserStore } from '/@/store/modules/system/user';

const user = useUserStore();
const router = useRouter();
function go(path) {
  router.push(path);
}

const metricsLoading = ref(false);
const metricsError = ref('');
const metrics = ref(null);

function metricValue(key) {
  const row = metrics.value;
  if (!row || row[key] == null || row[key] === '') return '—';
  return row[key];
}

async function loadOverview() {
  metricsLoading.value = true;
  metricsError.value = '';
  try {
    const res = await getRequest('/localShop/overview');
    const data = res?.data;
    if (!data || typeof data !== 'object') {
      metrics.value = null;
      metricsError.value = '概览数据缺失';
      return;
    }
    metrics.value = data;
  } catch (e) {
    metrics.value = null;
    metricsError.value = e?.data?.msg || e?.msg || '指标加载失败，请重试';
  } finally {
    metricsLoading.value = false;
  }
}

onMounted(() => {
  if (user.administratorFlag) loadOverview();
});
</script>

<template>
  <div class="soul-home">
    <div class="soul-home-card">
      <div class="mark">🪐</div>
      <div class="title">AlicoChat泛娱乐社交开源后台</div>
      <div class="sub" v-if="!user.administratorFlag">请从左侧菜单选择已授权的功能</div>
      <template v-else>
      <div class="sub">从左侧菜单或下方入口进入本地社交运营</div>
      <div class="soul-home-metrics">
        <div class="soul-metric">
          <div class="lbl">用户量</div>
          <div class="num">{{ metricsLoading ? '…' : metricValue('users') }}</div>
        </div>
        <div class="soul-metric warn">
          <div class="lbl">待办工单</div>
          <div class="num">{{ metricsLoading ? '…' : metricValue('pending') }}</div>
        </div>
        <div class="soul-metric">
          <div class="lbl">邀请绑定</div>
          <div class="num">{{ metricsLoading ? '…' : metricValue('invited') }}</div>
        </div>
        <div class="soul-metric ok">
          <div class="lbl">通话中</div>
          <div class="num">{{ metricsLoading ? '…' : metricValue('calls') }}</div>
        </div>
      </div>
      <div v-if="metricsError" class="soul-home-metric-error">
        <span>{{ metricsError }}</span>
        <a-button size="small" @click="loadOverview">重试</a-button>
      </div>
      <div class="actions">
        <a-button type="primary" class="pri" @click="go('/user')">用户列表</a-button>
        <a-button @click="go('/ops/cases')">运营中心</a-button>
        <a-button @click="go('/ops/posts')">动态管理</a-button>
        <a-button @click="go('/ops/ad-report')">广告报表</a-button>
        <a-button @click="go('/banner')">Banner</a-button>
        <a-button @click="go('/review')">女神审核</a-button>
      </div>
      </template>
    </div>
  </div>
</template>

<style scoped lang="less">
.soul-home { height: 100%; display: flex; align-items: center; justify-content: center; padding: 24px; }
.soul-home-card { width: min(860px, 100%); min-height: 420px; border-radius: 18px; background: radial-gradient(600px 300px at 50% 20%, #fff1f4, #fff 70%); border: 1px solid #f0eef4; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 18px; padding: 40px 24px;
  .mark { width: 84px; height: 84px; border-radius: 26px; background: linear-gradient(135deg, #ff9aad, #a77bff); display: grid; place-items: center; font-size: 40px; }
  .title { font-size: 32px; font-weight: 800; color: #1f1d2b; text-align: center; }
  .sub { color: #8a8699; }
  .actions { display: flex; gap: 10px; flex-wrap: wrap; justify-content: center; margin-top: 8px; }
  .pri { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
}
.soul-home-metrics {
  width: 100%;
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 12px;
}
.soul-metric {
  background: #fff;
  border: 1px solid #eeeaf5;
  border-radius: 14px;
  padding: 14px 16px;
  box-shadow: 0 1px 2px rgba(20,19,26,.04);
  text-align: left;
}
.soul-metric .lbl { color: #8a8699; font-size: 12px; }
.soul-metric .num { font-size: 28px; font-weight: 700; color: #1f1b2d; line-height: 1.2; margin-top: 4px; }
.soul-metric.warn .num { color: #f5a524; }
.soul-metric.ok .num { color: #3bb273; }
.soul-home-metric-error {
  display: flex;
  align-items: center;
  gap: 8px;
  color: #cf1322;
  font-size: 13px;
}
@media (max-width: 720px) {
  .soul-home-metrics { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}
</style>
