-- Migration 041: a full free trial (owner's choice: 3 days, TRIAL_DAYS) once the email is confirmed.
-- The trial is an ordinary entitlement on a hidden plan, so every gate already treats it as a pass.
-- One per account, and only for accounts that have never had any access before.
INSERT INTO plans (code, name, kind, duration_days, active, sort, includes) VALUES
  ('trial', 'Free full trial', 'pass', 3, false, 9, '{simulator}')
ON CONFLICT (code) DO NOTHING;

ALTER TABLE entitlements DROP CONSTRAINT IF EXISTS entitlements_source_check;
ALTER TABLE entitlements ADD CONSTRAINT entitlements_source_check
  CHECK (source IN ('access_code', 'admin_grant', 'store_apple', 'store_google', 'web', 'trial'));

CREATE OR REPLACE FUNCTION grant_trial(p_user uuid, p_days integer, p_now timestamptz) RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN
  IF p_days IS NULL OR p_days <= 0 THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM users WHERE id = p_user AND status = 'active' AND email_verified_at IS NOT NULL) THEN RETURN false; END IF;
  IF EXISTS (SELECT 1 FROM entitlements WHERE user_id = p_user) THEN RETURN false; END IF;
  RETURN grant_entitlement(p_user, 'trial', 'trial', 'trial:' || p_user::text, p_days, p_now, NULL, 'Free full trial');
END $$;
