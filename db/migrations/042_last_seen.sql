-- Migration 042: who is using the simulator now. users.last_seen_at is refreshed (at most once a
-- minute per person) on every signed-in request; the admin users list shows it, can sort by it,
-- and counts people seen in the last 5 minutes.
ALTER TABLE users ADD COLUMN IF NOT EXISTS last_seen_at timestamptz;

CREATE OR REPLACE FUNCTION touch_user(p_user uuid, p_now timestamptz) RETURNS void LANGUAGE sql AS $$
  UPDATE users SET last_seen_at = p_now WHERE id = p_user AND (last_seen_at IS NULL OR last_seen_at < p_now - interval '50 seconds');
$$;

CREATE OR REPLACE FUNCTION online_now(p_now timestamptz) RETURNS integer LANGUAGE sql STABLE AS $$
  SELECT count(*)::int FROM users WHERE status = 'active' AND last_seen_at > p_now - interval '5 minutes';
$$;

DROP FUNCTION IF EXISTS admin_find_users(text, text);
CREATE OR REPLACE FUNCTION admin_find_users(p_query text, p_sort text DEFAULT 'newest') RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH u AS (
    SELECT x.*, (SELECT max(s.created_at) FROM sessions s WHERE s.user_id = x.id) AS last_sign_in
    FROM users x
    WHERE x.status <> 'deleted'
      AND (p_query = '' OR x.email ILIKE '%' || replace(replace(p_query, '%', ''), '_', '') || '%')
  ), picked AS (
    SELECT * FROM u
    ORDER BY CASE WHEN p_sort = 'email' THEN email END,
             CASE WHEN p_sort = 'oldest' THEN created_at END,
             CASE WHEN p_sort = 'last_sign_in' THEN last_sign_in END DESC NULLS LAST,
             CASE WHEN p_sort = 'active' THEN last_seen_at END DESC NULLS LAST,
             created_at DESC
    LIMIT 200
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'email', p.email, 'status', p.status, 'mfaEnabled', p.totp_enabled_at IS NOT NULL,
           'emailVerified', p.email_verified_at IS NOT NULL, 'createdAt', p.created_at,
           'lastSignInAt', p.last_sign_in, 'lastSeenAt', p.last_seen_at,
           'access', user_access(p.id, now()),
           'roles', coalesce((SELECT jsonb_agg(r.code ORDER BY r.id) FROM user_roles ur JOIN roles r ON r.id = ur.role_id
                              WHERE ur.user_id = p.id), '[]'::jsonb))
         ORDER BY CASE WHEN p_sort = 'email' THEN p.email END,
                  CASE WHEN p_sort = 'oldest' THEN p.created_at END,
                  CASE WHEN p_sort = 'last_sign_in' THEN p.last_sign_in END DESC NULLS LAST,
                  CASE WHEN p_sort = 'active' THEN p.last_seen_at END DESC NULLS LAST,
                  p.created_at DESC), '[]'::jsonb)
  FROM picked p;
$$;
