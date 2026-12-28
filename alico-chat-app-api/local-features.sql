CREATE TABLE IF NOT EXISTS local_favorite (
 owner INT NOT NULL, post INT NOT NULL, created TIMESTAMP DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY(owner,post)
);
CREATE TABLE IF NOT EXISTS local_feature (
 feature VARCHAR(32) PRIMARY KEY, title VARCHAR(32) NOT NULL, enabled INT NOT NULL DEFAULT 1
);
INSERT IGNORE INTO local_feature(feature,title) VALUES
 ('vip30','模拟月卡 30 天'),('vip90','模拟季卡 90 天'),('vip365','模拟年卡 365 天'),
 ('recharge','模拟充值'),('voice','语音通话'),('video','视频通话'),('invite','邀请码绑定');
