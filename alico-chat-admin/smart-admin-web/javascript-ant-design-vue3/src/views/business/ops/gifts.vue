<template>
  <div class="soul-ops-page">
    <APageHeader title="礼物商城" subtitle="配置礼物单价、会员专属、上架与库存。">
      <template #extra><a-button :loading="loading" @click="load">刷新</a-button></template>
    </APageHeader>
    <a-alert v-if="error" type="error" :message="error" show-icon style="margin-bottom:12px">
      <template #action><a-button size="small" @click="load">重试</a-button></template>
    </a-alert>
    <ADataTable row-key="slot" :loading="loading" :data-source="data.catalog || []" :pagination="false">
        <a-table-column title="礼物">
          <template #default="{ record }">
            <span class="gift-cell">
              <span class="gift-thumb"><i class="gift-sprite" :style="giftSprite(record.slot)"></i></span>
              <span class="gift-name">{{ record.name }}</span>
            </span>
            <a-tag v-if="record.premium === 1" color="purple">VIP</a-tag>
          </template>
        </a-table-column>
        <a-table-column title="金币单价">
          <template #default="{ record }">
            <a-input-number v-model:value="record.price" :precision="0" :min="1" :max="100000" />
          </template>
        </a-table-column>
        <a-table-column title="会员专属">
          <template #default="{ record }">
            <a-switch v-model:checked="record.premium" :checked-value="1" :un-checked-value="0" />
          </template>
        </a-table-column>
        <a-table-column title="上架">
          <template #default="{ record }">
            <a-switch v-model:checked="record.enabled" :checked-value="1" :un-checked-value="0" />
          </template>
        </a-table-column>
        <a-table-column title="背包持有量" data-index="stock" />
        <a-table-column title="操作">
          <template #default="{ record }">
            <a-button type="primary" @click="save(record)">保存</a-button>
          </template>
        </a-table-column>
      </ADataTable>
  </div>
</template>
<script setup>
import { onMounted } from 'vue';
import { APageHeader, ADataTable } from '/@/components/soul';
import { useLocalShopSummary, giftSprite } from './use-local-shop';
const { data, loading, error, load, save } = useLocalShopSummary();
onMounted(load);
</script>
<style scoped>
.soul-ops-page { padding: 4px 2px 24px; }
.soul-table-card { background:#fff; border-radius:14px; box-shadow:0 1px 2px rgba(20,19,26,.04); }
:deep(.ant-table-thead > tr > th) { background:#f7f5fb !important; color:#5d596b; font-weight:600; }
:deep(.ant-btn-primary) { background: linear-gradient(135deg, #ff8ea3, #f26f8d); border: none; }
:deep(.ant-tag) { border-radius: 999px; }
.gift-cell { display:inline-flex; align-items:center; gap:10px; }
.gift-thumb { width:40px; height:40px; border-radius:10px; background:#23222c; display:inline-grid; place-items:center; overflow:hidden; }
.gift-sprite { width:34px; height:34px; display:block; background-size:400% 400%; background-repeat:no-repeat; }
.gift-name { font-weight:600; margin-right:8px; }
</style>
