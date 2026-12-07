-- Migration 034: deleting an account removes the person's personal data.
-- Before this, "Delete my account" only marked the user as deleted and ended the sessions,
-- while the email, name, notes and certificates stayed. The privacy policy promises removal.
-- Study statistics (answers, attempts, mastery) stay, tied to the now anonymous account, so
-- question statistics are not lost; payment records (entitlements) stay for accounting and fraud.

CREATE OR REPLACE FUNCTION erase_user(p_user uuid) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  UPDATE users
     SET email = 'deleted-' || p_user::text || '@deleted.invalid',
         display_name = NULL,
         password_hash = '!deleted',
         exam_target_date = NULL,
         totp_secret_enc = NULL, totp_pending_enc = NULL, totp_enabled_at = NULL,
         status = 'deleted',
         updated_at = now()
   WHERE id = p_user;
  UPDATE sessions SET revoked_at = now() WHERE user_id = p_user AND revoked_at IS NULL;
  DELETE FROM email_tokens WHERE user_id = p_user;
  DELETE FROM mfa_recovery_codes WHERE user_id = p_user;
  DELETE FROM question_notes WHERE user_id = p_user;
  DELETE FROM question_bookmarks WHERE user_id = p_user;
  DELETE FROM notifications WHERE user_id = p_user;
  DELETE FROM certificates WHERE user_id = p_user;
  DELETE FROM course_certificates WHERE user_id = p_user;
  INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, after)
  VALUES (p_user, 'user.erase', 'user', p_user::text, '{}'::jsonb);
END $$;
