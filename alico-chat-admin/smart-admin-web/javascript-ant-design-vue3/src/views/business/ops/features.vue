<template>
  <div class="soul-ops-page">
    <APageHeader title="功能配置" subtitle="开关业务功能；刷新客户端后更新入口。">
      <template #extra><a-button :loading="loading || ledgerLoading" @click="refreshPage">刷新</a-button></template>
    </APageHeader>
    <a-alert
      style="margin-bottom:12px"
      message="动态广场关闭时同步暂停发布和互动。关闭套餐不影响已开通有效期；关闭通话不打断已接通线路。"
    />
    <a-card class="paid-chat-card" title="私聊付费（轻量）" :bordered="false">
      <a-alert type="info" show-icon :message="PAID_CHAT_ADMIN_NOTE" style="margin-bottom:12px" />
      <a-space direction="vertical" style="width:100%">
        <div class="paid-row">
          <div>
            <div class="paid-title">单条内容付费</div>
            <div class="paid-key">feature: chatPaidContent</div>
          </div>
          <template v-if="paid.single">
            <a-switch :checked="paid.single.enabled===1" @change="v => save({ feature: paid.single.feature, enabled: v ? 1 : 0 })" />
          </template>
          <a-tag v-else color="orange">未接通：summary.features 中无此键</a-tag>
        </div>
        <div class="paid-row">
          <div>
            <div class="paid-title">整个私聊付费</div>
            <div class="paid-key">feature: chatPaidSession</div>
          </div>
          <template v-if="paid.session">
            <a-switch :checked="paid.session.enabled===1" @change="v => save({ feature: paid.session.feature, enabled: v ? 1 : 0 })" />
          </template>
          <a-tag v-else color="orange">未接通：summary.features 中无此键</a-tag>
        </div>
        <div class="paid-chat-note">
          流水来自 GET /localShop/ledger。可按 kind 区分「单条解锁」和「私聊入口」。
        </div>
      </a-space>
    </a-card>
    <AFilterBar :show-query="false" @reset="featureQuery=''">
      <a-input-search v-model:value="featureQuery" allow-clear placeholder="搜索功能名称或配置键" style="width:360px" />
    </AFilterBar>
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="feature" :loading="loading" :data-source="filteredFeatures" :pagination="false">
        <a-table-column title="功能" data-index="title" />
        <a-table-column title="配置键">
          <template #default="{ record }"><a-tag color="blue">{{ record.feature }}</a-tag></template>
        </a-table-column>
        <a-table-column title="允许新操作">
          <template #default="{ record }">
            <a-switch :checked="record.enabled===1" @change="v => save({ feature: record.feature, enabled: v ? 1 : 0 })" />
          </template>
        </a-table-column>
      </ADataTable>

    <APageHeader title="金币流水" subtitle="按类型区分单条解锁与私聊入口。" />
    <AFilterBar :show-query="true" @query="searchLedger" @reset="resetLedger">
      <a-select v-model:value="ledgerKind" allow-clear placeholder="流水类型" style="width:200px" :options="ledgerKinds" />
      <a-input v-model:value="ledgerUid" allow-clear placeholder="用户 ID" style="width:160px" @pressEnter="searchLedger" />
    </AFilterBar>
    <a-alert v-if="ledgerError" type="error" :message="ledgerError" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="loadLedger">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="id" :loading="ledgerLoading" :data-source="ledgerItems" :pagination="false">
      <a-table-column title="时间" data-index="stamp" />
      <a-table-column title="用户 ID" data-index="uid" />
      <a-table-column title="类型" data-index="kind" />
      <a-table-column title="金币" data-index="amount" />
      <a-table-column title="请求编号" data-index="ref" />
    </ADataTable>
    <div class="soul-pager">
      <a-pagination
        :current="ledgerPage"
        :page-size="ledgerPageSize"
        :total="ledgerTotal"
        :show-size-changer="true"
        :page-size-options="['20', '50', '100']"
        :show-total="ledgerTotalText"
        @change="onLedgerPage"
      />
    </div>
  </div>
</template>
<script setup>
import { computed, onMounted, ref } from 'vue';
import { getRequest } from '/@/lib/axios.js';
import { APageHeader, AFilterBar, ADataTable } from '/@/components/soul';
import { useLocalShopSummary, findPaidChatFeatures, PAID_CHAT_ADMIN_NOTE } from './use-local-shop';
const featureQuery = ref('');
const { data, loading, error, load, save } = useLocalShopSummary();
const paid = computed(() => findPaidChatFeatures(data.value.features || []));
const filteredFeatures = computed(() => {
  const q = featureQuery.value.trim().toLowerCase();
  const list = data.value.features || [];
  if (!q) return list;
  return list.filter((f) => (f.title + f.feature).toLowerCase().includes(q));
});

const ledgerKinds = [
  { label: '单条解锁', value: '单条解锁' },
  { label: '私聊入口', value: '私聊入口' },
  { label: '单条解锁收入', value: '单条解锁收入' },
  { label: '私聊入口收入', value: '私聊入口收入' },
];
const ledgerKind = ref(undefined);
const ledgerUid = ref('');
const ledgerPage = ref(1);
const ledgerPageSize = ref(20);
const ledgerTotal = ref(0);
const ledgerItems = ref([]);
const ledgerLoading = ref(false);
const ledgerError = ref('');
function ledgerTotalText(n) { return '共 ' + n + ' 条'; }

let ledgerVersion = 0;
async function loadLedger() {
  const version = ++ledgerVersion;
  ledgerLoading.value = true;
  ledgerError.value = '';
  try {
    const params = { page: ledgerPage.value, pageSize: Math.min(ledgerPageSize.value || 20, 100) };
    if (ledgerKind.value) params.kind = ledgerKind.value;
    const uid = String(ledgerUid.value || '').trim();
    if (uid) {
      if (!/^[0-9]+$/.test(uid)) {
        ledgerError.value = '用户 ID 须为数字';
        ledgerItems.value = [];
        ledgerTotal.value = 0;
        return;
      }
      params.uid = Number(uid);
    }
    const res = await getRequest('/localShop/ledger', params);
    if (version !== ledgerVersion) return;
    const data = res.data || {};
    ledgerItems.value = data.items || [];
    ledgerTotal.value = Number(data.total || 0);
    ledgerPage.value = Number(data.page || ledgerPage.value);
    ledgerPageSize.value = Number(data.pageSize || ledgerPageSize.value);
  } catch (e) {
    if (version !== ledgerVersion) return;
    ledgerTotal.value = 0;
    ledgerItems.value = [];
    ledgerError.value = e?.data?.msg || e?.msg || '流水加载失败，请重试';
  } finally {
    if (version === ledgerVersion) ledgerLoading.value = false;
  }
}
function searchLedger() {
  ledgerPage.value = 1;
  loadLedger();
}
function resetLedger() {
  ledgerKind.value = undefined;
  ledgerUid.value = '';
  ledgerPage.value = 1;
  ledgerPageSize.value = 20;
  loadLedger();
}
function onLedgerPage(nextPage, nextSize) {
  ledgerPage.value = nextPage || 1;
  if (nextSize) ledgerPageSize.value = Math.min(Number(nextSize), 100);
  loadLedger();
}

function refreshPage() {
  load();
  loadLedger();
}

onMounted(refreshPage);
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
.paid-chat-card { margin-bottom:12px; border-radius:14px; background:#fff; box-shadow:0 1px 2px rgba(20,19,26,.04); }
.paid-row { display:flex; align-items:center; justify-content:space-between; gap:12px; padding:8px 0; border-bottom:1px solid #f0eef4; }
.paid-row:last-of-type { border-bottom:none; }
.paid-title { font-weight:600; color:#1f1b2d; }
.paid-key { color:#8a8699; font-size:12px; margin-top:2px; }
.paid-chat-note { color:#8a8699; font-size:13px; margin-top:8px; }
.soul-pager { display:flex; justify-content:flex-end; margin-top:12px; }
</style>
