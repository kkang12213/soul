-- 在 local-ads.sql 后导入。position 1 沿用原素材的 ref_id。
CREATE TABLE IF NOT EXISTS local_ad_plan (
  slot varchar(12) NOT NULL,
  pos int unsigned NOT NULL,
  caption varchar(40) NOT NULL DEFAULT '',
  destination varchar(12) NOT NULL DEFAULT 'none',
  duration int NOT NULL DEFAULT 3,
  active int NOT NULL DEFAULT 1,
  starts bigint NOT NULL DEFAULT 0,
  ends bigint NOT NULL DEFAULT 0,
  weight int NOT NULL DEFAULT 1,
  daily_cap int NOT NULL DEFAULT 0,
  vip_free int NOT NULL DEFAULT 0,
  tracking int NOT NULL DEFAULT 1,
  revision int NOT NULL DEFAULT 0,
  PRIMARY KEY(slot,pos)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS local_ad_view (
  ticket char(36) PRIMARY KEY,
  uid int unsigned NOT NULL,
  slot varchar(12) NOT NULL,
  pos int unsigned NOT NULL,
  day_no int NOT NULL,
  issued bigint NOT NULL,
  viewed bigint DEFAULT NULL,
  clicked bigint DEFAULT NULL,
  tracking int NOT NULL,
  clickable int NOT NULL,
  KEY quota(uid,slot,pos,day_no),
  KEY report(slot,pos,tracking,day_no)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT IGNORE INTO local_ad_plan(slot,pos,caption,destination,duration)
SELECT SUBSTRING_INDEX(`key`,'.',-1),1,title,remark,CAST(value_format AS UNSIGNED)
FROM oc_custom_config WHERE `key` IN ('local.ad.splash','local.ad.banner');
