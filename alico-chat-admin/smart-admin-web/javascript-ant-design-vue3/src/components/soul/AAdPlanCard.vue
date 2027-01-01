<template>
  <a-card class="a-ad-plan-card" :title="(ad.label || placements[ad.slot] || ad.slot) + ' · 计划 ' + ad.pos">
    <template #extra>
      <a-space>
        <a-tag :color="phaseColor">{{ ad.phase }}</a-tag>
        <a-switch
          v-if="ad.pos === 1"
          :checked="ad.enabled === 1"
          :disabled="ad.saving"
          checked-children="广告位开"
          un-checked-children="广告位关"
          @change="(v) => $emit('toggle', ad, v)"
        />
      </a-space>
    </template>
    <a-space direction="vertical" style="width: 100%">
      <a-space wrap>
        <a-upload accept="image/jpeg,image/png" :show-upload-list="false" :before-upload="(file) => $emit('choose', ad, file)">
          <a-button>{{ ad.file?.name || '选择图片' }}</a-button>
        </a-upload>
        <a-button v-if="ad.media" @click="$emit('preview', ad.media)">预览已保存图片</a-button>
        <a-input v-model:value="ad.caption" :maxlength="40" placeholder="广告标题（选填）" style="min-width: 200px" />
        <a-select v-model:value="ad.destination" :options="destinations" style="min-width: 140px" />
      </a-space>
      <a-space wrap>
        <span>上线 <a-date-picker v-model:value="ad.startDate" show-time value-format="X" placeholder="立即" /></span>
        <span>下线 <a-date-picker v-model:value="ad.endDate" show-time value-format="X" placeholder="不限" /></span>
      </a-space>
      <a-space wrap>
        <span>{{ (placements[ad.slot] || '') + (timed ? '秒数' : '轮播秒数') }}
          <a-input-number v-model:value="ad.seconds" :min="1" :max="timed ? 10 : 120" :precision="0" />
        </span>
        <span>权重 <a-input-number v-model:value="ad.weight" :min="1" :max="10000" :precision="0" /></span>
        <span>每日上限 <a-input-number v-model:value="ad.dailyCap" :min="0" :max="10000" :precision="0" /></span>
      </a-space>
      <a-space wrap>
        <span>计划启用 <a-switch :checked="ad.active === 1" @change="(v) => (ad.active = v ? 1 : 0)" /></span>
        <span>VIP 免广告 <a-switch :checked="ad.vipFree === 1" @change="(v) => (ad.vipFree = v ? 1 : 0)" /></span>
        <span>曝光点击统计 <a-switch :checked="ad.tracking === 1" @change="(v) => (ad.tracking = v ? 1 : 0)" /></span>
        <a-button type="primary" :loading="ad.saving" @click="$emit('save', ad)">保存广告</a-button>
      </a-space>
      <a-typography-text>
        今日曝光 {{ ad.todayViews }} · 今日点击 {{ ad.todayClicks }} · 累计曝光 {{ ad.impressions }} · 累计点击 {{ ad.clicks }} · 点击率
        {{ ad.impressions ? ((100 * ad.clicks) / ad.impressions).toFixed(2) + '%' : '—' }}
      </a-typography-text>
      <div v-if="previewSrc"><a-image :src="previewSrc" :width="180" /></div>
    </a-space>
  </a-card>
</template>
<script setup>
import { computed } from 'vue';
import { destinations, placements, timedSlot } from '/@/views/business/ops/use-local-shop';

const props = defineProps({
  ad: { type: Object, required: true },
  previewSrc: { type: String, default: '' },
});
defineEmits(['save', 'toggle', 'choose', 'preview']);

const timed = computed(() => timedSlot(props.ad.slot));
const phaseColor = computed(() =>
  props.ad.phase === '投放中' ? 'success' : props.ad.phase === '已暂停' ? 'default' : 'processing'
);
</script>
<style scoped>
.a-ad-plan-card {
  margin-bottom: 12px;
  border-radius: 14px;
}
</style>
