-- Migration 039: record which daily question batches (content/daily/YYYY-MM-DD.xlsx)
-- the server has loaded, so each file is imported and published once.
CREATE TABLE IF NOT EXISTS daily_batch_loads (
  file      text PRIMARY KEY,
  loaded_at timestamptz NOT NULL DEFAULT now(),
  summary   jsonb NOT NULL DEFAULT '{}'::jsonb
);

-- The first active administrator: daily batches are imported and published in their name.
CREATE OR REPLACE FUNCTION daily_batch_actor() RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT u.id FROM users u JOIN user_roles ur ON ur.user_id = u.id JOIN roles r ON r.id = ur.role_id
  WHERE r.code = 'administrator' AND u.status = 'active' ORDER BY u.created_at LIMIT 1;
$$;
