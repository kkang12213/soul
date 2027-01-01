<template>
  <div class="soul-ops-page">
    <APageHeader title="运营中心" subtitle="处理注销、举报、客服等工单。注销/举报通过仅为受理。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <AListCapNotice :cap="500" />
    <div v-if="data.overview" class="soul-metrics">
      <div class="soul-metric"><div class="lbl">用户</div><div class="num">{{ data.overview.users }}</div></div>
      <div class="soul-metric warn"><div class="lbl">待办</div><div class="num">{{ data.overview.pending }}</div></div>
      <div class="soul-metric"><div class="lbl">邀请绑定</div><div class="num">{{ data.overview.invited }}</div></div>
      <div class="soul-metric ok"><div class="lbl">通话中</div><div class="num">{{ data.overview.calls }}</div></div>
    </div>
    <a-alert
      type="warning"
      show-icon
      style="margin-bottom:12px"
      message="本地模拟审核。注销通过 = 受理，不删除账号；举报通过 = 受理，不自动封号。处罚需另做。"
    />
    <AFilterBar :show-query="false" :show-reset="false">
      <a-checkbox v-model:checked="signoffOnly">只看注销申请</a-checkbox>
    </AFilterBar>
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable :key="String(signoffOnly)" row-key="id" :loading="loading" :data-source="rows" :pagination="false">
        <a-table-column title="申请人" data-index="owner" />
        <a-table-column title="类型">
          <template #default="{ record }">
            <a-tag :color="record.kind==='注销申请'?'magenta':(record.kind==='举报'?'purple':'blue')">{{ record.kind }}</a-tag>
          </template>
        </a-table-column>
        <a-table-column title="对象 ID" data-index="peer" />
        <a-table-column title="说明" data-index="note" />
        <a-table-column title="处理结果">
          <template #default="{ record }">
            <template v-if="record.state==='pending'">
              <a-input v-model:value="record.reply" placeholder="填写回复" :maxlength="200" style="margin-bottom:8px" />
              <a-space>
                <a-button type="link" :disabled="!String(record.reply||'').trim()" @click="openConfirm(record,'approved')">
                  {{ approveLabel(record) }}
                </a-button>
                <a-button type="link" danger :disabled="!String(record.reply||'').trim()" @click="openConfirm(record,'rejected')">拒绝</a-button>
              </a-space>
            </template>
            <span v-else>
              {{ record.state==='approved' ? (record.kind==='注销申请' || record.kind==='举报' ? '已受理' : '已通过') : '已拒绝' }}
              · {{ record.reply }}
            </span>
          </template>
        </a-table-column>
      </ADataTable>
    <AConfirmModal
      v-model:open="confirmOpen"
      :title="confirmTitle"
      :content="confirmContent"
      :hint="confirmHint"
      :danger="confirmDecision==='rejected'"
      :ok-text="confirmDecision==='rejected' ? '确认拒绝' : '确认受理'"
      @confirm="doDecide"
    />
  </div>
</template>
<script setup>
import { computed, onMounted, ref } from 'vue';
import { APageHeader, AListCapNotice, AFilterBar, AConfirmModal, ADataTable } from '/@/components/soul';
import { useLocalShopSummary } from './use-local-shop';
const signoffOnly = ref(false);
const confirmOpen = ref(false);
const confirmDecision = ref('approved');
const current = ref(null);
const { data, loading, error, load, save } = useLocalShopSummary();
const rows = computed(() => {
  const list = data.value.cases || [];
  return signoffOnly.value ? list.filter((row) => row.kind === '注销申请') : list;
});
function approveLabel(record) {
  return record.kind === '注销申请' || record.kind === '举报' ? '受理' : '通过';
}
const confirmTitle = computed(() => (confirmDecision.value === 'rejected' ? '确认拒绝' : '确认受理/通过'));
const confirmContent = computed(() => {
  const r = current.value;
  if (!r) return '';
  if (confirmDecision.value === 'rejected') return '确认拒绝该工单？';
  if (r.kind === '注销申请') return '确认受理该注销申请？';
  if (r.kind === '举报') return '确认受理该举报？';
  return '确认通过该工单？';
});
const confirmHint = computed(() => {
  const r = current.value;
  if (!r || confirmDecision.value === 'rejected') return '';
  if (r.kind === '注销申请') return '受理不等于删除账号。账号不会因此被删除。';
  if (r.kind === '举报') return '受理不会自动封号。处罚需另做操作。';
  return '';
});
function openConfirm(record, decision) {
  current.value = record;
  confirmDecision.value = decision;
  confirmOpen.value = true;
}
async function doDecide() {
  const record = current.value;
  if (!record) return;
  await save({ caseId: record.id, decision: confirmDecision.value, reply: record.reply });
  confirmOpen.value = false;
}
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
