-- Callcut Credit Ledger & Seedance Generation Jobs (Cloudflare D1 / SQLite)

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  plan TEXT NOT NULL DEFAULT 'free', -- 'free' | 'pro'
  credit_balance INTEGER NOT NULL DEFAULT 20,
  starter_granted INTEGER NOT NULL DEFAULT 20,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS credit_ledger (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  delta INTEGER NOT NULL,           -- negative for reservation, positive for grant/refund
  reason TEXT NOT NULL,             -- 'starter_grant' | 'reserve' | 'refund_on_failure' | 'topup'
  job_id TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (user_id) REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS generation_jobs (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  elevenlabs_job_id TEXT NOT NULL,
  tier TEXT NOT NULL,               -- 'seedance2_0Free' | 'seedance2_5Free' | 'seedance2_5Pro'
  credits_reserved INTEGER NOT NULL,
  credits_refunded INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'pending', -- 'pending' | 'completed' | 'failed'
  content_url TEXT,
  error_message TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (user_id) REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS daily_spend (
  spend_date TEXT PRIMARY KEY,      -- YYYY-MM-DD (UTC)
  free_credits_spent INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX IF NOT EXISTS idx_jobs_user ON generation_jobs(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_ledger_user ON credit_ledger(user_id, created_at DESC);
