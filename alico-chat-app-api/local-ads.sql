INSERT IGNORE INTO local_feature(feature,title,enabled) VALUES
 ('splash','开屏广告',0),('banner','首页横幅广告',0);

INSERT INTO oc_custom_config(`key`,title,remark,value_format)
SELECT seed.code,'','none','3' FROM (
 SELECT 'local.ad.splash' AS code UNION ALL SELECT 'local.ad.banner'
) seed WHERE NOT EXISTS (SELECT 1 FROM oc_custom_config c WHERE c.`key`=seed.code);
