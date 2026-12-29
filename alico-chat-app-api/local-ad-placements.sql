-- 在 local-ad-plans.sql 后执行，已有开关、计划和统计均保留。
INSERT IGNORE INTO local_feature(feature,title,enabled) VALUES
 ('stream','信息流广告',0),('popup','弹窗广告',0),('floating','悬浮广告',0);

INSERT IGNORE INTO local_ad_plan(slot,pos,duration) VALUES
 ('stream',1,15),('popup',1,5),('floating',1,15);
