-- Migration 031: candidates can practise a published case study on its own.
-- Before this, the API sent the questions with their keys straight to the browser, and the page
-- looked for a key field that does not exist, so every answer showed as wrong with no explanation.
-- Now the API strips keys and rationales before replying, and grades answers on the server.
-- Only questions whose latest version is published are listed.

DROP FUNCTION IF EXISTS case_set_json(uuid, uuid);

CREATE OR REPLACE FUNCTION case_set_json(p_case uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'id', c.id, 'publicCode', c.public_code, 'title', c.title, 'scenario', c.scenario,
    'titleAr', coalesce(c.title_ar, ''), 'scenarioAr', coalesce(c.scenario_ar, ''),
    'language', c.language, 'exhibits', case_exhibits(c.id),
    'questions', coalesce((
      SELECT jsonb_agg(engine_question(m.version_id, 'published') ORDER BY m.case_ordinal)
      FROM case_members(c.id) m WHERE m.workflow_state = 'published'), '[]'::jsonb))
  FROM case_studies c WHERE c.id = p_case AND c.status = 'published';
$$;

-- One question of a published case, for grading. NULL when it is not part of that case.
CREATE OR REPLACE FUNCTION case_question(p_case uuid, p_version uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT engine_question(m.version_id, 'published')
  FROM case_studies c, case_members(c.id) m
  WHERE c.id = p_case AND c.status = 'published' AND m.version_id = p_version AND m.workflow_state = 'published';
$$;
