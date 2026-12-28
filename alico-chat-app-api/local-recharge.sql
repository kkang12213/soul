CREATE TABLE IF NOT EXISTS local_recharge (
  ledger_id BIGINT PRIMARY KEY,
  channel VARCHAR(12) NOT NULL,
  yuan INT NOT NULL,
  FOREIGN KEY (ledger_id) REFERENCES local_ledger(id)
);
