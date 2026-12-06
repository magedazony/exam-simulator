// "Ask the coach" after a practice answer.
//
// Two modes:
// - guide (default, free, no external service): the reply is built from the question's own
//   reviewed explanation and option rationales.
// - ai (optional): an OpenAI-compatible chat endpoint set by AI_COACH_URL, AI_COACH_KEY and
//   AI_COACH_MODEL. The model only sees the question, the candidate's answer and the approved
//   explanation, and is told to answer from that material only. Any failure falls back to guide.
//
// The coach is only available after the question is answered, so it never leaks the key early.

import type { Question } from '../../exam-engine/src/index.ts';

export interface CoachConfig { url: string; key: string; model: string }

export interface CoachInput {
  question: Question;
  selected: string[];
  correct: boolean;
  explanation: Record<string, unknown>;
  explanationAr: Record<string, unknown> | null;
  message: string;
  language: 'en' | 'ar';
}

const str = (v: unknown): string => (typeof v === 'string' ? v.trim() : '');

/** Free reply from the reviewed explanation only. */
export function guideReply(i: CoachInput): string {
  const ar = i.language === 'ar';
  const ex = ar && i.explanationAr && Object.keys(i.explanationAr).length ? i.explanationAr : i.explanation;
  const opt = (id: string) => i.question.options.find((o) => o.id === id);
  const text = (o: { text: string; textAr?: string | null } | undefined) => (o ? (ar && o.textAr ? o.textAr : o.text) : '');
  const why = (o: { rationale?: string | null; rationaleAr?: string | null } | undefined) => (o ? str(ar && o.rationaleAr ? o.rationaleAr : o.rationale) : '');
  const lines: string[] = [];
  const singleLike = i.question.type === 'single' || i.question.type === 'multiple';
  if (singleLike && !i.correct) {
    for (const id of i.selected) {
      const o = opt(id);
      if (o && !o.isCorrect && why(o)) lines.push((ar ? `اخترت «${text(o)}»: ` : `You chose "${text(o)}": `) + why(o));
    }
    const right = i.question.options.filter((o) => o.isCorrect);
    for (const o of right) lines.push((ar ? `الإجابة الأفضل «${text(o)}»: ` : `The better answer is "${text(o)}": `) + (why(o) || ''));
  }
  if (str(ex.whyCorrect)) lines.push(str(ex.whyCorrect));
  if (str(ex.mindset)) lines.push((ar ? 'طريقة التفكير: ' : 'Mindset: ') + str(ex.mindset));
  if (str(ex.keyConcept)) lines.push((ar ? 'المفهوم الأساسي: ' : 'Key concept: ') + str(ex.keyConcept));
  if (!lines.length) lines.push(ar ? 'راجع شرح السؤال وأسباب كل اختيار بالأسفل.' : 'Review the explanation and the reason for each option below.');
  return lines.join('\n');
}

/** The material the model may use, in plain text. */
export function groundingText(i: CoachInput): string {
  const q = i.question;
  const opts = q.options.map((o, n) => `${n + 1}. ${o.text}${o.textAr ? ` / ${o.textAr}` : ''}${o.meta?.match ? ` -> ${o.meta.match}` : ''}${q.type === 'single' || q.type === 'multiple' ? (o.isCorrect ? ' [correct]' : ' [not correct]') : ''}${o.rationale ? `\n   Reason: ${o.rationale}` : ''}`).join('\n');
  const chosen = i.selected.map((id) => q.options.find((o) => o.id === id)?.text ?? id).join('; ');
  const ex = (e: Record<string, unknown> | null) => (e ? ['whyCorrect', 'mindset', 'keyConcept'].map((k) => str(e[k])).filter(Boolean).join('\n') : '');
  return `Question (${q.type}): ${q.stem}${q.stemAr ? `\nArabic: ${q.stemAr}` : ''}\nOptions:\n${opts}\nCandidate answered: ${chosen} (${i.correct ? 'correct' : 'not correct'})\nApproved explanation:\n${ex(i.explanation)}${i.explanationAr ? `\nArabic explanation:\n${ex(i.explanationAr)}` : ''}`;
}

export async function coachReply(cfg: CoachConfig | null, i: CoachInput, fetchImpl: typeof fetch = fetch): Promise<{ mode: 'ai' | 'guide'; reply: string }> {
  if (!cfg) return { mode: 'guide', reply: guideReply(i) };
  const system = 'You are a study coach for a project management exam practice app. Answer the learner using ONLY the material given. '
    + 'If the material does not cover the question, say so briefly and suggest reviewing the explanation. Do not invent facts, standards, page numbers or exam rules. '
    + `Reply in ${i.language === 'ar' ? 'Egyptian Arabic, keeping technical terms in English' : 'plain English'}, in at most 120 words.`;
  try {
    const ctl = new AbortController();
    const timer = setTimeout(() => ctl.abort(), 15_000);
    const res = await fetchImpl(cfg.url.replace(/\/+$/, '') + '/chat/completions', {
      method: 'POST',
      signal: ctl.signal,
      headers: { 'content-type': 'application/json', authorization: `Bearer ${cfg.key}` },
      body: JSON.stringify({ model: cfg.model, temperature: 0.2, max_tokens: 400, messages: [
        { role: 'system', content: system },
        { role: 'user', content: `${groundingText(i)}\n\nLearner's question: ${i.message}` },
      ] }),
    }).finally(() => clearTimeout(timer));
    if (!res.ok) throw new Error(`coach provider ${res.status}`);
    const data = await res.json() as { choices?: Array<{ message?: { content?: string } }> };
    const reply = str(data.choices?.[0]?.message?.content);
    if (!reply) throw new Error('empty coach reply');
    return { mode: 'ai', reply: reply.slice(0, 2000) };
  } catch (e) {
    console.error('coach fallback', (e as Error).message);
    return { mode: 'guide', reply: guideReply(i) };
  }
}
