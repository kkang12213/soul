INSERT IGNORE INTO local_feature(feature,title,enabled) VALUES
 ('wechat','模拟微信支付',1),('alipay','模拟支付宝',1),('legacy','旧版未指定模拟渠道',1);
INSERT INTO oc_custom_config(`key`,title,value)
SELECT seed.code,seed.label,seed.amount FROM (
 SELECT 'local.initial' AS code,'首次创建钱包 · 金币' AS label,'70' AS amount
 UNION ALL
 SELECT 'local.daily' AS code,'普通签到 · 金币' AS label,'10' AS amount
 UNION ALL
 SELECT 'local.member' AS code,'会员签到 · 金币' AS label,'20' AS amount
 UNION ALL
 SELECT 'local.pack800' AS code,'800 金币 · 模拟元价' AS label,'8' AS amount
 UNION ALL
 SELECT 'local.pack1710' AS code,'1710 金币 · 模拟元价' AS label,'19' AS amount
 UNION ALL
 SELECT 'local.pack5220' AS code,'5220 金币 · 模拟元价' AS label,'58' AS amount
 UNION ALL
 SELECT 'local.pack11880' AS code,'11880 金币 · 模拟元价' AS label,'132' AS amount
 UNION ALL
 SELECT 'local.pack26820' AS code,'26820 金币 · 模拟元价' AS label,'298' AS amount
 UNION ALL
 SELECT 'local.pack53820' AS code,'53820 金币 · 模拟元价' AS label,'598' AS amount
 UNION ALL
 SELECT 'local.pack115200' AS code,'115200 金币 · 模拟元价' AS label,'1280' AS amount
 UNION ALL
 SELECT 'local.pack268920' AS code,'268920 金币 · 模拟元价' AS label,'2988' AS amount
 UNION ALL
 SELECT 'local.pack449820' AS code,'449820 金币 · 模拟元价' AS label,'4998' AS amount
) seed
WHERE NOT EXISTS (SELECT 1 FROM oc_custom_config c WHERE c.`key`=seed.code);
