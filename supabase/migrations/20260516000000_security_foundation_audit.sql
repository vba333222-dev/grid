-- Create dedicated schema for audit logs to maintain clear separation from business tables
CREATE SCHEMA IF NOT EXISTS audit;

-- Create Security Audit Logs Table
CREATE TABLE IF NOT EXISTS audit.security_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    action TEXT NOT NULL,
    ip_address TEXT,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Enable Row Level Security
ALTER TABLE audit.security_logs ENABLE ROW LEVEL SECURITY;

-- Policy: Allow authenticated users to insert their own audit logs
CREATE POLICY "Allow authenticated inserts" ON audit.security_logs
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = user_id);

-- Policy: Allow service role full access for administrative aggregation
CREATE POLICY "Allow service role full access" ON audit.security_logs
    FOR ALL TO service_role
    USING (true)
    WITH CHECK (true);

-- Create Index for high-performance querying by user and time
CREATE INDEX IF NOT EXISTS idx_security_logs_user_time ON audit.security_logs(user_id, created_at);
