-- 仅添加开关，重复执行保留运营选择。
INSERT IGNORE INTO local_feature(feature,title,enabled) VALUES
 ('signoff','账号注销申请（仅工单）',1),
 ('ledger','完整金币账单与筛选',1),
 ('history','查看更早的私聊记录',1),
 ('pin','新增会话置顶',1),
 ('mute','新增消息免打扰',1),
 ('visit','新增资料访客记录',1),
 ('adult','18 岁生日准入（自报，非实名）',0);
