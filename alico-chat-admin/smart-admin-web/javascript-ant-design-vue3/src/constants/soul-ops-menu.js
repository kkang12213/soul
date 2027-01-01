/**
 * Soul 运营侧栏信息架构（PRD §4.2）
 * 前端注入：DB 已有同 path 时复用并归入目录；缺失则合成菜单。
 * 不改 SQL / Java。进销存与 OA 不隐藏（待确认）。
 */
import { MENU_TYPE_ENUM } from '/@/constants/system/menu-const';

const C = MENU_TYPE_ENUM.CATALOG.value;
const M = MENU_TYPE_ENUM.MENU.value;

/** 合成菜单 ID 段，避免与库内 ID 冲突 */
const ID = {
  content: 91000,
  asset: 91100,
  ops: 91200,
  ads: 91300,
  reach: 91400,
  config: 91500,
};

/**
 * 目标侧栏（仅业务页）。系统 / 进销存 / OA 保持原样。
 * path 已存在于登录菜单时：只调整 parentId/sort/menuName，不新建。
 */
export const SOUL_OPS_MENU_SPEC = [
  { menuId: ID.content, menuName: '内容与审核', menuType: C, parentId: 0, sort: 11, icon: 'AuditOutlined', path: null, component: null },
  { menuId: ID.content + 1, menuName: '动态管理', menuType: M, parentId: ID.content, sort: 1, path: '/ops/posts', component: '/business/ops/posts.vue', icon: 'FileTextOutlined' },
  { menuId: ID.content + 2, menuName: '图片审核', menuType: M, parentId: ID.content, sort: 2, path: '/ops/media', component: '/business/ops/media.vue', icon: 'FileImageOutlined' },
  { menuId: ID.content + 3, menuName: '女神审核', menuType: M, parentId: ID.content, sort: 3, path: '/review', component: '/business/review/goddess/list.vue', icon: 'MehOutlined', preferExisting: true },
  { menuId: ID.content + 4, menuName: 'Banner', menuType: M, parentId: ID.content, sort: 4, path: '/banner', component: '/business/banner/list.vue', icon: 'BlockOutlined', preferExisting: true },

  { menuId: ID.asset, menuName: '虚拟资产', menuType: C, parentId: 0, sort: 12, icon: 'GiftOutlined', path: null, component: null },
  { menuId: ID.asset + 1, menuName: '礼物商城', menuType: M, parentId: ID.asset, sort: 1, path: '/ops/gifts', component: '/business/ops/gifts.vue', icon: 'GiftOutlined' },
  { menuId: ID.asset + 2, menuName: '金币配置', menuType: M, parentId: ID.asset, sort: 2, path: '/ops/rules', component: '/business/ops/rules.vue', icon: 'MoneyCollectOutlined' },
  { menuId: ID.asset + 3, menuName: '会员权益', menuType: M, parentId: ID.asset, sort: 3, path: '/ops/members', component: '/business/ops/members.vue', icon: 'CrownOutlined' },
  { menuId: ID.asset + 4, menuName: '赠送记录', menuType: M, parentId: ID.asset, sort: 4, path: '/ops/orders', component: '/business/ops/orders.vue', icon: 'ShoppingOutlined' },
  { menuId: ID.asset + 5, menuName: '模拟充值记录', menuType: M, parentId: ID.asset, sort: 5, path: '/ops/recharges', component: '/business/ops/recharges.vue', icon: 'PayCircleOutlined' },

  { menuId: ID.ops, menuName: '运营', menuType: C, parentId: 0, sort: 13, icon: 'CustomerServiceOutlined', path: null, component: null },
  { menuId: ID.ops + 1, menuName: '运营中心', menuType: M, parentId: ID.ops, sort: 1, path: '/ops/cases', component: '/business/ops/cases.vue', icon: 'SolutionOutlined' },
  { menuId: ID.ops + 2, menuName: '系统公告', menuType: M, parentId: ID.ops, sort: 2, path: '/ops/notices', component: '/business/ops/notices.vue', icon: 'NotificationOutlined' },
  { menuId: ID.ops + 3, menuName: '邀请关系', menuType: M, parentId: ID.ops, sort: 3, path: '/ops/invites', component: '/business/ops/invites.vue', icon: 'TeamOutlined' },

  { menuId: ID.ads, menuName: '投放', menuType: C, parentId: 0, sort: 14, icon: 'FundOutlined', path: null, component: null },
  { menuId: ID.ads + 1, menuName: '广告管理', menuType: M, parentId: ID.ads, sort: 1, path: '/ops/ads', component: '/business/ops/ads.vue', icon: 'FundProjectionScreenOutlined' },
  { menuId: ID.ads + 2, menuName: '广告报表', menuType: M, parentId: ID.ads, sort: 2, path: '/ops/ad-report', component: '/business/ops/ad-report.vue', icon: 'BarChartOutlined' },

  { menuId: ID.reach, menuName: '通讯与触达', menuType: C, parentId: 0, sort: 15, icon: 'PhoneOutlined', path: null, component: null },
  { menuId: ID.reach + 1, menuName: '通话记录', menuType: M, parentId: ID.reach, sort: 1, path: '/ops/calls', component: '/business/ops/calls.vue', icon: 'PhoneOutlined' },
  { menuId: ID.reach + 2, menuName: '离线推送', menuType: M, parentId: ID.reach, sort: 2, path: '/ops/deliveries', component: '/business/ops/deliveries.vue', icon: 'CloudUploadOutlined' },
  { menuId: ID.reach + 3, menuName: '短信记录', menuType: M, parentId: ID.reach, sort: 3, path: '/ops/sms', component: '/business/ops/sms.vue', icon: 'MessageOutlined' },

  { menuId: ID.config, menuName: '配置', menuType: C, parentId: 0, sort: 16, icon: 'SettingOutlined', path: null, component: null },
  { menuId: ID.config + 1, menuName: '功能配置', menuType: M, parentId: ID.config, sort: 1, path: '/ops/features', component: '/business/ops/features.vue', icon: 'ControlOutlined' },
  // 资料查询：独立性待确认 → 挂在配置下保持可达
  { menuId: ID.config + 2, menuName: '资料查询', menuType: M, parentId: ID.config, sort: 2, path: '/ops/profiles', component: '/business/ops/profiles.vue', icon: 'IdcardOutlined' },
];

export const LIST_CAPS = {
  media: 60,
  cases: 500,
  orders: 100,
  recharges: 100,
  calls: 100,
  deliveries: 100,
  sms: 100,
  notices: 100,
  posts: 200,
  invites: null,
  profiles: null,
  members: null,
  gifts: null,
  rules: null,
  features: null,
};

function normPath(p) {
  if (!p) return '';
  return p.startsWith('/') ? p : '/' + p;
}

function baseMenu(spec) {
  return {
    menuId: spec.menuId,
    menuName: spec.menuName,
    menuType: spec.menuType,
    parentId: spec.parentId,
    sort: spec.sort,
    path: spec.path,
    component: spec.component,
    icon: spec.icon || null,
    permsType: 1,
    apiPerms: null,
    webPerms: null,
    frameUrl: null,
    frameFlag: false,
    cacheFlag: false,
    visibleFlag: true,
    disabledFlag: false,
    deletedFlag: false,
  };
}

/**
 * 合并 Soul 运营菜单到登录返回的 menuList。
 */
export function mergeSoulOpsMenus(menuList) {
  const list = Array.isArray(menuList) ? menuList.map((m) => ({ ...m })) : [];
  const byPath = new Map();
  for (const m of list) {
    const p = normPath(m.path);
    if (p) byPath.set(p, m);
  }
  const byId = new Map(list.map((m) => [m.menuId, m]));

  for (const spec of SOUL_OPS_MENU_SPEC) {
    if (spec.menuType === C) {
      if (!byId.has(spec.menuId)) {
        const row = baseMenu(spec);
        list.push(row);
        byId.set(row.menuId, row);
      }
      continue;
    }
    const path = normPath(spec.path);
    const existing = byPath.get(path);
    if (existing) {
      existing.parentId = spec.parentId;
      if (spec.sort != null) existing.sort = spec.sort;
      if (spec.menuName) existing.menuName = spec.menuName;
      if (!existing.component && spec.component) existing.component = spec.component;
      existing.visibleFlag = true;
      existing.disabledFlag = false;
      continue;
    }
    if (byId.has(spec.menuId)) continue;
    const row = baseMenu(spec);
    list.push(row);
    byId.set(row.menuId, row);
    if (path) byPath.set(path, row);
  }

  const user = byPath.get('/user');
  if (user) {
    user.visibleFlag = true;
    if (user.menuName === '用户管理') user.menuName = '用户列表';
  }

  return list;
}
