CREATE TABLE IF NOT EXISTS local_gift (
 slot INT PRIMARY KEY, name VARCHAR(32) NOT NULL UNIQUE, price INT NOT NULL,
 premium INT NOT NULL DEFAULT 0, enabled INT NOT NULL DEFAULT 1,
 CHECK(price BETWEEN 1 AND 100000)
);
INSERT INTO local_gift(slot,name,price,premium) VALUES
(0,'玫瑰',5,0),(1,'奶茶',10,0),(2,'甜甜圈',15,0),(3,'小熊',20,0),
(4,'星球',35,0),(5,'烟花',50,0),(6,'钻戒',88,0),(7,'城堡',128,0),
(8,'心动之翼',66,0),(9,'惊喜礼盒',99,0),(10,'粉色跑车',288,0),(11,'星海鲸鱼',320,0),
(12,'星光皇冠',188,1),(13,'水晶鞋',299,1),(14,'月亮湾',399,1),(15,'独角兽',520,1)
ON DUPLICATE KEY UPDATE slot=local_gift.slot;
CREATE TABLE IF NOT EXISTS local_bag (
 user_id INT UNSIGNED NOT NULL, slot INT NOT NULL, paid INT NOT NULL,
 quantity INT UNSIGNED NOT NULL, PRIMARY KEY(user_id,slot,paid)
);
CREATE TABLE IF NOT EXISTS local_media (
 media_id CHAR(36) PRIMARY KEY, owner_id INT UNSIGNED NOT NULL, target VARCHAR(12) NOT NULL,
 peer INT UNSIGNED NOT NULL DEFAULT 0, ref_id BIGINT DEFAULT NULL, photo MEDIUMBLOB,
 created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP, UNIQUE(target,ref_id), INDEX(owner_id,target)
);
