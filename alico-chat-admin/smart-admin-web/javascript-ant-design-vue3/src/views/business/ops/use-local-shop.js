import { LIST_CAPS } from '/@/constants/soul-ops-menu';
import { ref } from 'vue';
import { message } from 'ant-design-vue';
import { getRequest, postRequest } from '/@/lib/axios.js';
import { localAvatar } from '/@/views/business/user/local-avatar';
import giftsSprite from '/@/assets/images/gifts.webp';

export const placements = { splash: '开屏', banner: '横幅', stream: '信息流', popup: '弹窗', floating: '悬浮' };
export const destinations = ['不跳转', '动态广场', '消息列表', '我的页面'].map((label, i) => ({
  label,
  value: ['none', 'feed', 'inbox', 'mine'][i],
}));
export const channels = { wechat: '微信支付', alipay: '支付宝', legacy: '未指定' };
export const pushTypes = { message: '新消息', voice: '语音', video: '视频' };
export const states = {
  ringing: '响铃中',
  connecting: '接通中',
  connected: '通话中',
  ended: '已结束',
  interrupted: '已中断',
  failed: '失败',
  declined: '已拒绝',
  cancelled: '已取消',
  missed: '未接听',
  seen: '在线确认',
  pending: '待投递',
  published: '已发布',
  unbound: '未绑定',
  skipped: '已跳过',
};

export function giftSprite(slot) {
  const s = Number(slot) || 0;
  return {
    backgroundImage: 'url(' + giftsSprite + ')',
    backgroundPosition: ((s % 4) * 100) / 3 + '% ' + Math.floor(s / 4) * (100 / 3) + '%',
  };
}

export function timedSlot(slot) {
  return slot === 'splash' || slot === 'popup';
}

/** 私聊付费相关 feature 键（后端未提供时页面只展示说明） */
export const PAID_CHAT_FEATURE_KEYS = {
  // 后端 local-chat-paid.sql / hub.enabled 实际键
  single: ['chatPaidContent', 'chat_paid_message', 'paid_message', 'dm_content_paid', 'chatContentPaid'],
  session: ['chatPaidSession', 'chat_paid_session', 'paid_chat', 'dm_session_paid', 'chatSessionPaid'],
};

export const PAID_LEDGER_KINDS = ['single_unlock', 'session_unlock', 'chat_unlock_message', 'chat_unlock_session', 'chat_paid_content', 'chat_paid_session'];
/** 管理端无独立流水接口时，仅作展示说明 */
export const PAID_CHAT_ADMIN_NOTE =
  '私聊付费开关依赖 local_feature 键 chatPaidContent / chatPaidSession。流水来自 GET /localShop/ledger，可按 kind 区分「单条解锁」和「私聊入口」。';

export function findPaidChatFeatures(features) {
  const list = features || [];
  const pick = (keys) => list.find((f) => keys.includes(f.feature));
  return {
    single: pick(PAID_CHAT_FEATURE_KEYS.single) || null,
    session: pick(PAID_CHAT_FEATURE_KEYS.session) || null,
  };
}

export function useLocalShopSummary() {
  const data = ref({});
  const photos = ref({});
  const loading = ref(false);
  const error = ref('');

  async function load() {
    loading.value = true;
    error.value = '';
    try {
      const res = await getRequest('/localShop/summary');
      data.value = res.data || {};
      (data.value.ads || []).forEach((ad) => {
        ad.startDate = ad.starts ? String(ad.starts) : undefined;
        ad.endDate = ad.ends ? String(ad.ends) : undefined;
      });
      (data.value.rules || []).forEach((r) => {
        r.draft = Number(r.amount);
      });
      photos.value = {};
      (data.value.members || []).forEach((m) => {
        m.date = m.expiry ? String(m.expiry) : undefined;
      });
      await Promise.all(
        (data.value.members || []).map(async (m) => {
          const raw = m.avatar || '';
          m.avatarUrl = raw.startsWith('http') || raw.startsWith('data:') ? raw : await localAvatar(raw);
        })
      );
    } catch (e) {
      error.value = e?.data?.msg || e?.msg || e?.message || '加载失败，请重试';
    } finally {
      loading.value = false;
    }
  }

  async function preview(key) {
    const res = await getRequest('/localShop/photo/' + key);
    photos.value[key] = res.data;
  }

  async function save(change) {
    await postRequest('/localShop/change', change);
    message.success('已保存');
    await load();
  }

  async function saveRule(record) {
    const amount = String(record.draft);
    await postRequest('/localShop/change', { rule: record.rule, amount, previous: record.amount });
    record.amount = amount;
    message.success('已保存');
  }

  function chooseAd(ad, file) {
    if (file.size > 5242880 || !['image/png', 'image/jpeg'].includes(file.type)) {
      message.error('请选择 5 MB 内的 JPEG 或 PNG');
    } else {
      ad.file = file;
    }
    return false;
  }

  function addPlan(slot) {
    const plans = (data.value.ads || []).filter((a) => a.slot === slot);
    const base = plans[0] || { label: placements[slot], seconds: 5 };
    data.value.ads.push({
      slot,
      pos: Math.max(0, ...plans.map((a) => a.pos)) + 1,
      revision: -1,
      label: base.label || placements[slot],
      phase: '未保存',
      caption: '',
      destination: 'none',
      seconds: base.seconds || 5,
      weight: 1,
      dailyCap: 0,
      active: 0,
      vipFree: 0,
      tracking: 1,
      impressions: 0,
      clicks: 0,
      todayViews: 0,
      todayClicks: 0,
    });
  }

  async function refreshReport() {
    const { data: summary } = await getRequest('/localShop/summary');
    for (const ad of data.value.ads || []) {
      const current = (summary.ads || []).find((a) => a.slot === ad.slot && a.pos === ad.pos);
      if (current && ad.revision >= 0) {
        for (const key of ['phase', 'enabled', 'todayViews', 'todayClicks', 'impressions', 'clicks']) {
          ad[key] = current[key];
        }
      }
    }
  }

  async function saveAd(ad) {
    if (!ad.media && !ad.file) return message.error('请先选择图片');
    if (!ad.seconds || !ad.weight || ad.dailyCap == null) return message.error('请填写时长、权重和每日上限');
    if (ad.endDate && Number(ad.endDate) <= Number(ad.startDate || 0)) return message.error('下线时间必须晚于上线时间');
    const form = new FormData();
    form.append('starts', ad.startDate || 0);
    form.append('ends', ad.endDate || 0);
    for (const key of ['slot', 'pos', 'revision', 'caption', 'destination', 'seconds', 'active', 'weight', 'dailyCap', 'vipFree', 'tracking']) {
      form.append(key, ad[key]);
    }
    if (ad.file) form.append('file', ad.file);
    ad.saving = true;
    try {
      const res = await postRequest('/localShop/ad', form);
      if (ad.file) ad.media = res.data;
      ad.file = null;
      ad.revision++;
      message.success('广告已保存');
      await refreshReport();
    } finally {
      ad.saving = false;
    }
  }

  async function toggleAd(ad, on) {
    ad.saving = true;
    try {
      await postRequest('/localShop/change', { feature: ad.slot, enabled: on ? 1 : 0 });
      ad.enabled = on ? 1 : 0;
      const feat = (data.value.features || []).find((f) => f.feature === ad.slot);
      if (feat) feat.enabled = ad.enabled;
      await refreshReport();
    } finally {
      ad.saving = false;
    }
  }

  return {
    data,
    photos,
    loading,
    error,
    load,
    preview,
    save,
    saveRule,
    chooseAd,
    addPlan,
    refreshReport,
    saveAd,
    toggleAd,
  };
}
export { LIST_CAPS };
