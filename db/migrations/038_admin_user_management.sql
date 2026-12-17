-- Migration 038: full user management for administrators.
-- Administrators can now set a new temporary password, disable or re-enable an
-- account, end someone's paid access, and delete an account (personal data
-- removed through erase_user, as when people delete their own account).
-- Guards: never on your own account, and never leave the system without an
-- active administrator. Every action ends the person's sessions where it matters
-- and is written to the audit log.

-- The list now shows each person's access, last sign-in and status; deleted
-- (anonymised) accounts are left out.
CREATE OR REPLACE FUNCTION admin_find_users(p_query text) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'id', u.id, 'email', u.email, 'status', u.status, 'mfaEnabled', u.totp_enabled_at IS NOT NULL,
           'emailVerified', u.email_verified_at IS NOT NULL, 'createdAt', u.created_at,
           'lastSignInAt', (SELECT max(s.created_at) FROM sessions s WHERE s.user_id = u.id),
           'access', user_access(u.id, now()),
           'roles', coalesce((SELECT jsonb_agg(r.code ORDER BY r.id) FROM user_roles ur JOIN roles r ON r.id = ur.role_id
                              WHERE ur.user_id = u.id), '[]'::jsonb)) ORDER BY u.email), '[]'::jsonb)
  FROM (SELECT * FROM users
        WHERE status <> 'deleted'
          AND (p_query = '' OR email ILIKE '%' || replace(replace(p_query, '%', ''), '_', '') || '%')
        ORDER BY email LIMIT 50) u;
$$;

-- Raises unless p_user exists, is not the actor, and is not the last active administrator.
CREATE OR REPLACE FUNCTION admin_user_guard(p_user uuid, p_actor uuid) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM users WHERE id = p_user AND status <> 'deleted') THEN RAISE EXCEPTION 'E_NOT_FOUND'; END IF;
  IF p_user = p_actor THEN RAISE EXCEPTION 'E_SELF_ACTION'; END IF;
  IF EXISTS (SELECT 1 FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = p_user AND r.code = 'administrator')
     AND (SELECT count(DISTINCT u.id) FROM users u JOIN user_roles ur ON ur.user_id = u.id JOIN roles r ON r.id = ur.role_id
          WHERE r.code = 'administrator' AND u.status = 'active' AND u.id <> p_user) = 0 THEN
    RAISE EXCEPTION 'E_LAST_ADMIN';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION admin_set_user_status(p_user uuid, p_actor uuid, p_status text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  before text;
BEGIN
  IF p_status NOT IN ('active', 'disabled') THEN RAISE EXCEPTION 'E_UNKNOWN_STATUS'; END IF;
  PERFORM admin_user_guard(p_user, p_actor);
  SELECT status INTO before FROM users WHERE id = p_user;
  UPDATE users SET status = p_status, updated_at = now() WHERE id = p_user;
  IF p_status = 'disabled' THEN
    UPDATE sessions SET revoked_at = now() WHERE user_id = p_user AND revoked_at IS NULL;
  END IF;
  INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, before, after)
  VALUES (p_actor, CASE WHEN p_status = 'disabled' THEN 'user.disable' ELSE 'user.enable' END, 'user', p_user::text,
          jsonb_build_object('status', before), jsonb_build_object('status', p_status));
END $$;

CREATE OR REPLACE FUNCTION admin_set_password(p_user uuid, p_actor uuid, p_hash text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM users WHERE id = p_user AND status <> 'deleted') THEN RAISE EXCEPTION 'E_NOT_FOUND'; END IF;
  IF p_user = p_actor THEN RAISE EXCEPTION 'E_SELF_ACTION'; END IF;
  UPDATE users SET password_hash = p_hash, updated_at = now() WHERE id = p_user;
  UPDATE sessions SET revoked_at = now() WHERE user_id = p_user AND revoked_at IS NULL;
  DELETE FROM email_tokens WHERE user_id = p_user AND purpose = 'reset';
  INSERT INTO audit_logs (actor_id, action, entity_type, entity_id)
  VALUES (p_actor, 'user.password_reset_by_admin', 'user', p_user::text);
END $$;

-- Ends every current or future entitlement now. Returns how many were ended.
CREATE OR REPLACE FUNCTION admin_end_access(p_user uuid, p_actor uuid, p_now timestamptz) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
  n integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM users WHERE id = p_user AND status <> 'deleted') THEN RAISE EXCEPTION 'E_NOT_FOUND'; END IF;
  UPDATE entitlements
     SET starts_at = least(starts_at, p_now - interval '1 second'),
         ends_at = p_now,
         note = coalesce(note || ' · ', '') || 'Ended by an administrator'
   WHERE user_id = p_user AND ends_at > p_now;
  GET DIAGNOSTICS n = ROW_COUNT;
  INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, after)
  VALUES (p_actor, 'user.access_end', 'user', p_user::text, jsonb_build_object('ended', n));
  RETURN n;
END $$;

CREATE OR REPLACE FUNCTION admin_erase_user(p_user uuid, p_actor uuid) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM admin_user_guard(p_user, p_actor);
  DELETE FROM user_roles WHERE user_id = p_user;
  PERFORM erase_user(p_user);
  INSERT INTO audit_logs (actor_id, action, entity_type, entity_id)
  VALUES (p_actor, 'user.erase_by_admin', 'user', p_user::text);
END $$;
