-- Migration 033: importing with "update existing" + "apply the answer key" turned ordering and
-- matching questions into multiple-response questions with every option marked correct, and
-- numeric and hotspot questions into single-choice ones. The new versions failed validation
-- ("answer key is not valid for this type") or, if published, could not be answered properly.
-- 1. translate_questions_by_stem now changes the key only between single and multiple (and the
--    correct cell of a hotspot), never the type of other questions.
-- 2. repair_import_type_changes() puts back the type and correct options of every version whose
--    type was changed this way, copying them from the version before it. It is run once here and
--    can be run again safely.

CREATE OR REPLACE FUNCTION translate_questions_by_stem(p_actor uuid, p_norms jsonb, p_doc jsonb, p_apply_key boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  r record;
  latest question_versions%ROWTYPE;
  vid uuid;
  o jsonb;
  ids uuid[] := ARRAY[]::uuid[];
  skipped int := 0;
  ex jsonb := p_doc->'explanation';
  exar jsonb := p_doc->'explanationAr';
  keys text[];
  vtype text;
BEGIN
  SELECT array_agg(norm_text(x->>'text')) INTO keys
  FROM jsonb_array_elements(coalesce(p_doc->'options', '[]'::jsonb)) x WHERE (x->>'isCorrect')::boolean;

  FOR r IN
    SELECT DISTINCT q.id
    FROM questions q
    JOIN LATERAL (SELECT * FROM question_versions x WHERE x.question_id = q.id ORDER BY x.version_no DESC LIMIT 1) l ON true
    WHERE q.status <> 'archived' AND norm_text(l.stem) IN (SELECT jsonb_array_elements_text(p_norms))
  LOOP
    SELECT * INTO latest FROM question_versions WHERE question_id = r.id ORDER BY version_no DESC LIMIT 1;
    IF latest.workflow_state = 'draft' THEN
      vid := latest.id;
    ELSIF latest.workflow_state IN ('published', 'withdrawn') THEN
      vid := new_question_version(r.id, p_actor);
    ELSE
      skipped := skipped + 1;
      CONTINUE;
    END IF;

    UPDATE question_versions
       SET stem_ar = coalesce(nullif(btrim(p_doc->>'stemAr'), ''), stem_ar),
           language = CASE WHEN p_doc->>'language' IN ('en', 'ar') THEN p_doc->>'language' ELSE language END
     WHERE id = vid;

    FOR o IN SELECT * FROM jsonb_array_elements(coalesce(p_doc->'options', '[]'::jsonb)) LOOP
      UPDATE options
         SET text_ar = coalesce(nullif(btrim(o->>'textAr'), ''), text_ar),
             rationale_ar = coalesce(nullif(btrim(o->>'rationaleAr'), ''), rationale_ar),
             rationale = CASE WHEN p_apply_key THEN coalesce(nullif(btrim(o->>'rationale'), ''), rationale)
                              ELSE coalesce(nullif(btrim(rationale), ''), nullif(btrim(o->>'rationale'), '')) END,
             -- Arabic of a matching pair always; the rest of meta (pair, cell, tolerance) only with the key.
             meta = CASE WHEN jsonb_typeof(o->'meta') <> 'object' THEN meta
                         WHEN p_apply_key THEN coalesce(meta, '{}'::jsonb) || (o->'meta')
                         ELSE coalesce(meta, '{}'::jsonb) || jsonb_strip_nulls(jsonb_build_object('matchAr', nullif(btrim(o#>>'{meta,matchAr}'), ''))) END
       WHERE question_version_id = vid AND norm_text(text) = norm_text(o->>'text');
    END LOOP;

    -- The key is applied only between the same kind of question. Ordering, matching and numeric
    -- questions have no "correct options" (every option is part of the answer), so their type and
    -- options are never changed here; a hotspot keeps its type and only moves its correct cell.
    SELECT type_code INTO vtype FROM question_versions WHERE id = vid;
    IF p_apply_key AND keys IS NOT NULL AND cardinality(keys) > 0
       AND (SELECT count(*) FROM options WHERE question_version_id = vid AND norm_text(text) = ANY (keys)) = cardinality(keys)
       AND ((vtype IN ('single', 'multiple') AND coalesce(p_doc->>'type', 'single') IN ('single', 'multiple'))
            OR (vtype = 'hotspot' AND p_doc->>'type' = 'hotspot' AND cardinality(keys) = 1)) THEN
      UPDATE options SET is_correct = (norm_text(text) = ANY (keys)) WHERE question_version_id = vid;
      IF vtype <> 'hotspot' THEN
        UPDATE question_versions SET type_code = CASE WHEN cardinality(keys) > 1 THEN 'multiple' ELSE 'single' END WHERE id = vid;
      END IF;
    END IF;

    IF ex IS NOT NULL AND nullif(btrim(ex->>'whyCorrect'), '') IS NOT NULL THEN
      IF p_apply_key THEN
        INSERT INTO explanations (question_version_id, language, why_correct, mindset, key_concept, learning_objective)
        SELECT vid, v.language, ex->>'whyCorrect', nullif(ex->>'mindset', ''), nullif(ex->>'keyConcept', ''), nullif(ex->>'learningObjective', '')
        FROM question_versions v WHERE v.id = vid
        ON CONFLICT (question_version_id, language) DO UPDATE
          SET why_correct = EXCLUDED.why_correct,
              mindset = coalesce(EXCLUDED.mindset, explanations.mindset),
              key_concept = coalesce(EXCLUDED.key_concept, explanations.key_concept),
              learning_objective = coalesce(EXCLUDED.learning_objective, explanations.learning_objective);
      ELSE
        INSERT INTO explanations (question_version_id, language, why_correct, mindset, key_concept, learning_objective)
        SELECT vid, v.language, ex->>'whyCorrect', nullif(ex->>'mindset', ''), nullif(ex->>'keyConcept', ''), nullif(ex->>'learningObjective', '')
        FROM question_versions v WHERE v.id = vid
        ON CONFLICT (question_version_id, language) DO NOTHING;
      END IF;
    END IF;
    IF exar IS NOT NULL AND nullif(btrim(exar->>'whyCorrect'), '') IS NOT NULL THEN
      INSERT INTO explanations (question_version_id, language, why_correct, mindset, key_concept, learning_objective)
      SELECT vid, 'ar', exar->>'whyCorrect', nullif(exar->>'mindset', ''), nullif(exar->>'keyConcept', ''), nullif(exar->>'learningObjective', '')
      FROM question_versions v WHERE v.id = vid AND v.language <> 'ar'
      ON CONFLICT (question_version_id, language) DO UPDATE
        SET why_correct = EXCLUDED.why_correct,
            mindset = coalesce(EXCLUDED.mindset, explanations.mindset),
            key_concept = coalesce(EXCLUDED.key_concept, explanations.key_concept),
            learning_objective = coalesce(EXCLUDED.learning_objective, explanations.learning_objective);
    END IF;

    INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, after)
    VALUES (p_actor, 'question.translate', 'question_version', vid::text, jsonb_build_object('fromImport', true, 'applyKey', p_apply_key));
    ids := ids || vid;
  END LOOP;
  RETURN jsonb_build_object('versions', to_jsonb(ids), 'skipped', skipped);
END $$;

CREATE OR REPLACE FUNCTION repair_import_type_changes() RETURNS integer LANGUAGE plpgsql AS $$
DECLARE
  r record;
  target uuid;
  n integer := 0;
BEGIN
  FOR r IN
    SELECT v.id AS vid, v.question_id AS qid, v.workflow_state AS vstate, p.id AS pid, p.type_code AS ptype,
           (SELECT a.actor_id FROM audit_logs a WHERE a.entity_type = 'question_version' AND a.entity_id = v.id::text
              AND a.action = 'question.translate' ORDER BY a.id DESC LIMIT 1) AS actor
    FROM question_versions v
    JOIN question_versions p ON p.question_id = v.question_id AND p.version_no = v.version_no - 1
    WHERE p.type_code IN ('ordering', 'matching', 'numeric', 'hotspot')
      AND v.type_code IN ('single', 'multiple')
      AND v.version_no = (SELECT max(version_no) FROM question_versions w WHERE w.question_id = v.question_id)
      AND EXISTS (SELECT 1 FROM audit_logs a WHERE a.entity_type = 'question_version' AND a.entity_id = v.id::text
                  AND a.action = 'question.translate' AND (a.after->>'applyKey')::boolean)
  LOOP
    IF r.vstate = 'draft' THEN
      target := r.vid;
    ELSIF r.vstate IN ('published', 'withdrawn') THEN
      -- Published versions cannot change: a corrected draft is made for staff to publish.
      target := new_question_version(r.qid, r.actor);
    ELSE
      CONTINUE;  -- in review: left for the reviewers
    END IF;
    UPDATE question_versions SET type_code = r.ptype WHERE id = target;
    UPDATE options o SET is_correct = po.is_correct
      FROM options po
     WHERE o.question_version_id = target AND po.question_version_id = r.pid AND norm_text(po.text) = norm_text(o.text);
    INSERT INTO audit_logs (actor_id, action, entity_type, entity_id, after)
    VALUES (NULL, 'question.repair_type', 'question_version', target::text, jsonb_build_object('type', r.ptype, 'from', r.vid));
    n := n + 1;
  END LOOP;
  RETURN n;
END $$;

SELECT repair_import_type_changes();
