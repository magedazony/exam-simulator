-- Migration 032: billing hardening (audit 6 Dec 2026).
-- 1. restore_purchase granted a pass from any client-supplied transaction id and product id,
--    without asking the store. It is removed: /billing/restore now re-verifies the purchase token
--    with the store, like /billing/purchases.
-- 2. When the pass is granted but the store acknowledge/consume call fails, the purchase is kept
--    in store_pending_completions until a later retry succeeds, so staff can see it.

DROP FUNCTION IF EXISTS restore_purchase(uuid, text, text, timestamptz);

CREATE TABLE IF NOT EXISTS store_pending_completions (
  source          text NOT NULL,
  transaction_id  text NOT NULL,
  user_id         uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id      text NOT NULL,
  attempts        integer NOT NULL DEFAULT 1,
  last_error      text,
  first_failed_at timestamptz NOT NULL DEFAULT now(),
  last_failed_at  timestamptz NOT NULL DEFAULT now(),
  completed_at    timestamptz,
  PRIMARY KEY (source, transaction_id)
);
CREATE INDEX IF NOT EXISTS store_pending_open_idx ON store_pending_completions (first_failed_at) WHERE completed_at IS NULL;

CREATE OR REPLACE FUNCTION note_store_completion(p_source text, p_txn text, p_user uuid, p_product text, p_error text, p_now timestamptz)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_error IS NULL THEN
    UPDATE store_pending_completions SET completed_at = p_now
     WHERE source = p_source AND transaction_id = p_txn AND completed_at IS NULL;
  ELSE
    INSERT INTO store_pending_completions (source, transaction_id, user_id, product_id, last_error, first_failed_at, last_failed_at)
    VALUES (p_source, p_txn, p_user, p_product, left(p_error, 300), p_now, p_now)
    ON CONFLICT (source, transaction_id) DO UPDATE
      SET attempts = store_pending_completions.attempts + 1, last_error = EXCLUDED.last_error,
          last_failed_at = p_now, completed_at = NULL;
  END IF;
END $$;
