-- Migration 035: decision patterns, and a one-year pass.
--
-- Decision patterns: for situational single-choice and multiple-response questions, each option is
-- given a kind of action from its wording (escalate, document, wait or ignore, analyse first,
-- involve people, give orders, formal change process). Every answer then records which kinds were
-- offered, which one the learner chose and which one was right. From that we can say, with real
-- counts, "you escalated before using your own authority in 5 of 7 situations". These are plain,
-- explainable word rules, a hint for the learner and not a judgement of the person.

INSERT INTO plans (code, name, kind, duration_days, sort, includes) VALUES
  ('pass365', '365-day pass', 'pass', 365, 3, '{simulator}')
ON CONFLICT (code) DO NOTHING;
-- Shown after the 90-day pass and before the course plans.
UPDATE plans SET sort = 4 WHERE code = 'course90';
UPDATE plans SET sort = 5 WHERE code = 'bundle90';

CREATE OR REPLACE FUNCTION option_action(p_text text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN t ~ '\m(submit|raise|create|log|file) (a |the )?(formal )?change request\M' OR t ~ 'change control board' THEN 'formal_change'
    WHEN t ~ '\mescalat' OR t ~ '\m(inform|notify|tell|ask|consult|refer it to) (the )?(sponsor|senior management|management|steering committee|pmo|functional managers?)\M' THEN 'escalate'
    WHEN t ~ '\m(ignore|do nothing|take no action|wait (for|until)|postpone|defer)\M' THEN 'ignore'
    WHEN t ~ '^(document|record|log|note)\M' OR t ~ '^(update|add)\M.*\m(register|log|lessons learned)\M' THEN 'document'
    WHEN t ~ '^(analy[sz]e|assess|evaluate|review|investigate|determine|identify|understand|clarify|check|verify|examine|find out)\M' THEN 'analyze'
    WHEN t ~ '^(meet|discuss|talk|facilitate|collaborate|coach|work with|hold|engage|negotiate|involve|consult the team)\M' THEN 'collaborate'
    WHEN t ~ '^(instruct|tell|order|direct|assign|require|insist|force|mandate)\M' THEN 'direct'
  END
  FROM (SELECT lower(btrim(coalesce(p_text, ''))) AS t) x;
$$;

CREATE TABLE IF NOT EXISTS answer_decisions (
  id                  bigserial PRIMARY KEY,
  user_id             uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  question_version_id uuid NOT NULL REFERENCES question_versions(id) ON DELETE CASCADE,
  approach            text,
  offered             text[] NOT NULL,
  chosen              text,
  right_action        text,
  correct             boolean NOT NULL,
  answered_at         timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS answer_decisions_user_idx ON answer_decisions (user_id, answered_at DESC);

-- Records the kinds of action in one answer. Does nothing for other question types or when the
-- options carry no recognisable action.
CREATE OR REPLACE FUNCTION record_answer_decision(p_user uuid, p_version uuid, p_response jsonb, p_correct boolean)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v record; offered text[]; chosen text; right_action text;
BEGIN
  SELECT type_code, approach_code INTO v FROM question_versions WHERE id = p_version;
  IF v.type_code NOT IN ('single', 'multiple') THEN RETURN; END IF;
  SELECT array_agg(DISTINCT option_action(o.text)) FILTER (WHERE option_action(o.text) IS NOT NULL)
    INTO offered FROM options o WHERE o.question_version_id = p_version;
  IF offered IS NULL OR cardinality(offered) = 0 THEN RETURN; END IF;
  SELECT option_action(o.text) INTO chosen FROM options o
   WHERE o.question_version_id = p_version AND o.id::text IN (SELECT jsonb_array_elements_text(coalesce(p_response, '[]'::jsonb)))
   ORDER BY o.ordinal LIMIT 1;
  SELECT option_action(o.text) INTO right_action FROM options o
   WHERE o.question_version_id = p_version AND o.is_correct ORDER BY o.ordinal LIMIT 1;
  INSERT INTO answer_decisions (user_id, question_version_id, approach, offered, chosen, right_action, correct)
  VALUES (p_user, p_version, v.approach_code, offered, chosen, right_action, p_correct);
END $$;

-- Every answer (practice, case study, mock) already passes through record_answer_error.
CREATE OR REPLACE FUNCTION record_answer_error(p_user uuid, p_version uuid, p_response jsonb, p_correct boolean,
                                               p_time_ms integer, p_source text)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE c record; q uuid;
BEGIN
  BEGIN
    PERFORM record_answer_decision(p_user, p_version, p_response, p_correct);
  EXCEPTION WHEN OTHERS THEN NULL;  -- a hint must never stop an answer from being saved
  END;
  IF p_correct THEN RETURN NULL; END IF;
  SELECT question_id INTO q FROM question_versions WHERE id = p_version;
  SELECT * INTO c FROM classify_wrong_answer(p_version, p_response, coalesce(p_time_ms, 0));
  IF c.error_type IS NULL THEN RETURN NULL; END IF;
  INSERT INTO error_classifications (user_id, question_id, question_version_id, attempt_type, error_type, rule)
  VALUES (p_user, q, p_version, CASE WHEN p_source IN ('practice', 'mock', 'adaptive') THEN p_source ELSE 'practice' END, c.error_type, c.rule);
  RETURN c.error_type::text;
END $$;

-- The learner's decision patterns over the last 90 days: for each pattern, how many times it
-- happened out of how many situations where it could have. Only patterns with at least 3
-- situations are returned, most frequent first.
CREATE OR REPLACE FUNCTION decision_patterns(p_user uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH d AS (
    SELECT * FROM answer_decisions WHERE user_id = p_user AND answered_at > now() - interval '90 days'
  ), p AS (
    SELECT 'escalate_early' AS pattern,
           count(*) FILTER (WHERE chosen = 'escalate') AS n,
           count(*) AS of
      FROM d WHERE 'escalate' = ANY (offered) AND right_action IS DISTINCT FROM 'escalate'
    UNION ALL
    SELECT 'document_instead', count(*) FILTER (WHERE chosen = 'document'), count(*)
      FROM d WHERE 'document' = ANY (offered) AND right_action IS DISTINCT FROM 'document'
    UNION ALL
    SELECT 'wait_or_avoid', count(*) FILTER (WHERE chosen = 'ignore'), count(*)
      FROM d WHERE 'ignore' = ANY (offered) AND right_action IS DISTINCT FROM 'ignore'
    UNION ALL
    SELECT 'act_before_analysis', count(*) FILTER (WHERE NOT correct), count(*)
      FROM d WHERE right_action = 'analyze'
    UNION ALL
    SELECT 'order_instead_of_involve', count(*) FILTER (WHERE chosen = 'direct'), count(*)
      FROM d WHERE right_action = 'collaborate' AND 'direct' = ANY (offered)
    UNION ALL
    SELECT 'formal_process_in_agile', count(*) FILTER (WHERE chosen = 'formal_change'), count(*)
      FROM d WHERE approach = 'agile' AND 'formal_change' = ANY (offered) AND right_action IS DISTINCT FROM 'formal_change'
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object('pattern', pattern, 'count', n, 'of', of, 'percent', round(100.0 * n / of))
                            ORDER BY (n::numeric / of) DESC, n DESC), '[]'::jsonb)
  FROM p WHERE of >= 3 AND n > 0;
$$;

-- Account deletion keeps statistics anonymous; decisions are statistics, so they stay too.
