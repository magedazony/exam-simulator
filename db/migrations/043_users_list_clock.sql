-- Migration 043: the admin users list worked out each person's access with the database clock
-- (now()), while every other screen and endpoint uses the application's clock. The two agree in
-- production, but a pass granted against the application's clock could show as ended (or still
-- active) in the list, and the admin test, whose clock starts on 1 December 2026, failed from
-- 1 January 2027 when its 30-day pass ended by the database clock. The list now takes the time
-- to use, like user_access and online_now.
DROP FUNCTION IF EXISTS admin_find_users(text, text);
CREATE OR REPLACE FUNCTION admin_find_users(p_query text, p_sort text, p_now timestamptz) RETURNS jsonb LANGUAGE sql STABLE AS $$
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
           'access', user_access(p.id, p_now),
           'roles', coalesce((SELECT jsonb_agg(r.code ORDER BY r.id) FROM user_roles ur JOIN roles r ON r.id = ur.role_id
                              WHERE ur.user_id = p.id), '[]'::jsonb))
         ORDER BY CASE WHEN p_sort = 'email' THEN p.email END,
                  CASE WHEN p_sort = 'oldest' THEN p.created_at END,
                  CASE WHEN p_sort = 'last_sign_in' THEN p.last_sign_in END DESC NULLS LAST,
                  CASE WHEN p_sort = 'active' THEN p.last_seen_at END DESC NULLS LAST,
                  p.created_at DESC), '[]'::jsonb)
  FROM picked p;
$$;
