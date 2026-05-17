-- 20260517000000_add_expense_geolocation.sql

-- Table Geolocation Tracking
CREATE TABLE IF NOT EXISTS geolocation_tracking (
  id UUID PRIMARY KEY,
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  altitude DOUBLE PRECISION NOT NULL DEFAULT 0.0,
  accuracy DOUBLE PRECISION NOT NULL DEFAULT 0.0,
  speed DOUBLE PRECISION NOT NULL DEFAULT 0.0,
  heading DOUBLE PRECISION NOT NULL DEFAULT 0.0,
  timestamp BIGINT NOT NULL,
  is_synced SMALLINT NOT NULL DEFAULT 0,
  sync_mutation_id TEXT,
  battery_level DOUBLE PRECISION NOT NULL DEFAULT 1.0,
  tracking_mode TEXT NOT NULL DEFAULT 'ACTIVE'
);

CREATE INDEX IF NOT EXISTS idx_geo_timestamp ON geolocation_tracking(timestamp);

-- Table Expenses
CREATE TABLE IF NOT EXISTS expenses (
  id UUID PRIMARY KEY,
  title TEXT NOT NULL,
  description TEXT,
  amount DOUBLE PRECISION NOT NULL,
  currency TEXT NOT NULL DEFAULT 'USD',
  category TEXT NOT NULL DEFAULT 'MISCELLANEOUS',
  approval_status TEXT NOT NULL DEFAULT 'DRAFT',
  expense_date BIGINT NOT NULL,
  created_at BIGINT NOT NULL,
  updated_at BIGINT NOT NULL,
  receipt_path TEXT,
  receipt_upload_id TEXT,
  receipt_remote_url TEXT,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  project_id UUID REFERENCES projects(id) ON DELETE SET NULL,
  task_id UUID REFERENCES tasks(id) ON DELETE SET NULL,
  is_synced SMALLINT NOT NULL DEFAULT 0,
  sync_mutation_id TEXT,
  rejection_reason TEXT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE INDEX IF NOT EXISTS idx_expense_date ON expenses(expense_date);
CREATE INDEX IF NOT EXISTS idx_expense_status ON expenses(approval_status);

-- Table Expense Audit Log
CREATE TABLE IF NOT EXISTS expense_audit_log (
  id UUID PRIMARY KEY,
  expense_id UUID NOT NULL REFERENCES expenses(id) ON DELETE CASCADE,
  action TEXT NOT NULL,
  field_changed TEXT,
  previous_value TEXT,
  new_value TEXT,
  performed_at BIGINT NOT NULL,
  performed_by TEXT NOT NULL DEFAULT 'local_user'
);
