CREATE TABLE IF NOT EXISTS local_chat_paid (
  message_id BIGINT NOT NULL PRIMARY KEY,
  price INT NOT NULL,
  hint VARCHAR(20) NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS local_chat_unlock (
  message_id BIGINT NOT NULL,
  user_id INT NOT NULL,
  price INT NOT NULL,
  request_id VARCHAR(64) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (message_id, user_id),
  UNIQUE KEY user_request (user_id, request_id)
);
CREATE TABLE IF NOT EXISTS local_chat_gate (
  owner INT NOT NULL,
  peer INT NOT NULL,
  enabled TINYINT NOT NULL DEFAULT 0,
  price INT NOT NULL DEFAULT 0,
  PRIMARY KEY (owner, peer)
);
CREATE TABLE IF NOT EXISTS local_chat_gate_unlock (
  owner INT NOT NULL,
  payer INT NOT NULL,
  price INT NOT NULL,
  request_id VARCHAR(64) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (owner, payer),
  UNIQUE KEY payer_request (payer, request_id)
);
INSERT IGNORE INTO local_feature(feature,title,enabled) VALUES
  ('chatPaidContent','单条内容付费',1),
  ('chatPaidSession','整个私聊付费',1);
