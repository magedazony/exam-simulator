// "Ask the coach": guide replies come from the reviewed text; the optional provider sees only
// the question and its approved explanation, and any failure falls back to the guide.
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { coachReply, guideReply, groundingText } from '../src/coach.ts';
import type { CoachInput } from '../src/coach.ts';

const input = (language: 'en' | 'ar'): CoachInput => ({
  question: {
    id: 'q', versionId: 'v', type: 'single', stem: 'What should the PM do first?', stemAr: 'ماذا يفعل مدير المشروع أولًا؟',
    options: [
      { id: 'a', text: 'Escalate', textAr: 'التصعيد', isCorrect: false, rationale: 'Too early.', rationaleAr: 'مبكر جدًا.' },
      { id: 'b', text: 'Talk to the team', textAr: 'التحدث مع الفريق', isCorrect: true, rationale: 'Understand first.', rationaleAr: 'افهم أولًا.' },
    ],
  } as unknown as CoachInput['question'],
  selected: ['a'], correct: false,
  explanation: { whyCorrect: 'Understand the cause before escalating.', mindset: 'Act, then escalate.' },
  explanationAr: { whyCorrect: 'افهم السبب قبل التصعيد.' },
  message: 'why?', language,
});

describe('coach', () => {
  it('builds guide replies from the reviewed explanation, in the right language', () => {
    const en = guideReply(input('en'));
    assert.match(en, /You chose "Escalate": Too early\./);
    assert.match(en, /Understand the cause before escalating\./);
    const ar = guideReply(input('ar'));
    assert.match(ar, /اخترت «التصعيد»: مبكر جدًا\./);
    assert.match(ar, /افهم السبب قبل التصعيد\./);
  });

  it('sends only the grounding material to the provider and uses its reply', async () => {
    let sent: any = null;
    const fake = (async (url: string, init: any) => { sent = { url, body: JSON.parse(init.body), auth: init.headers.authorization }; return new Response(JSON.stringify({ choices: [{ message: { content: 'Because you should understand first.' } }] }), { status: 200 }); }) as unknown as typeof fetch;
    const r = await coachReply({ url: 'https://llm.example/v1/', key: 'k', model: 'm' }, input('en'), fake);
    assert.deepEqual(r, { mode: 'ai', reply: 'Because you should understand first.' });
    assert.equal(sent.url, 'https://llm.example/v1/chat/completions');
    assert.equal(sent.auth, 'Bearer k');
    assert.match(sent.body.messages[0].content, /ONLY the material/);
    assert.ok(sent.body.messages[1].content.includes(groundingText(input('en'))));
  });

  it('falls back to the guide when the provider fails or no provider is set', async () => {
    const bad = (async () => new Response('nope', { status: 500 })) as unknown as typeof fetch;
    assert.equal((await coachReply({ url: 'https://x', key: 'k', model: 'm' }, input('en'), bad)).mode, 'guide');
    assert.equal((await coachReply(null, input('en'))).mode, 'guide');
  });
});
