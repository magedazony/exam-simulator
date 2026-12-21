-- Migration 040: the admin users list can be sorted (newest first by default)
-- and shows up to 200 accounts with their sign-up and last sign-in times.
DROP FUNCTION IF EXISTS admin_find_users(text);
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
             created_at DESC
    LIMIT 200
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'email', p.email, 'status', p.status, 'mfaEnabled', p.totp_enabled_at IS NOT NULL,
           'emailVerified', p.email_verified_at IS NOT NULL, 'createdAt', p.created_at,
           'lastSignInAt', p.last_sign_in,
           'access', user_access(p.id, now()),
           'roles', coalesce((SELECT jsonb_agg(r.code ORDER BY r.id) FROM user_roles ur JOIN roles r ON r.id = ur.role_id
                              WHERE ur.user_id = p.id), '[]'::jsonb))
         ORDER BY CASE WHEN p_sort = 'email' THEN p.email END,
                  CASE WHEN p_sort = 'oldest' THEN p.created_at END,
                  CASE WHEN p_sort = 'last_sign_in' THEN p.last_sign_in END DESC NULLS LAST,
                  p.created_at DESC), '[]'::jsonb)
  FROM picked p;
$$;
