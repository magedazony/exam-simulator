// Checks every daily question batch in content/daily/*.xlsx without a database:
// the file reads the same way the admin Import screen reads it, every row is a
// complete bilingual AI-assisted draft with a usable answer key, the batch keeps
// to the "real-exam difficulty" rule (no easy questions, at least 60% hard), and
// every question is also in the master bank so the two files never drift apart.
//
//   cd packages/api && node --test test/daily-batches.test.ts

import assert from 'node:assert/strict';
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { describe, it } from 'node:test';

const ROOT = new URL('../../../', import.meta.url).pathname;
const { readXlsxSheets } = await import('../src/xlsx.ts');

type Json = Record<string, any>;
const html = readFileSync(`${ROOT}packages/admin-web/index.html`, 'utf8');
const gridToDrafts = new Function(html.slice(html.indexOf('function gridToDrafts'), html.indexOf('/** Case studies from a sheet')) + '; return gridToDrafts;')() as (g: unknown[][]) => Json[];

const dir = `${ROOT}content/daily/`;
const files = existsSync(dir) ? readdirSync(dir).filter((f) => /^\d{4}-\d{2}-\d{2}(-extra)?\.xlsx$/.test(f)).sort() : [];
const norm = (s: string) => s.replace(/\s+/g, ' ').trim().toLowerCase();

describe('daily question batches', () => {
  const bank = gridToDrafts(readXlsxSheets(readFileSync(`${ROOT}content/pmp-question-bank-complete.xlsx`))[0]!.rows);
  const bankStems = new Set(bank.map((d) => norm(String(d.stem))));

  it('has at least one batch file', () => assert.ok(files.length > 0, 'content/daily is empty'));

  // The journey test fails if a question served before answering contains "explanation",
  // "rationale" or "isCorrect" (its guard against leaking the key). On 26 December 2026 an
  // option reading "Accept the customs explanation…" made that test fail at random.
  it('no text a candidate sees before answering uses the words the key-leak guard looks for', () => {
    const leak = /isCorrect|rationale|explanation/i;
    for (const d of bank) {
      const seen = [d.stem, d.stemAr, ...d.options.flatMap((o: Json) => [o.text, o.textAr, o.match, o.matchAr])];
      for (const s of seen) assert.ok(!leak.test(String(s ?? '')), `"${String(d.stem).slice(0, 60)}": "${String(s).slice(0, 80)}"`);
    }
  });

  for (const file of files) {
    it(`${file}: complete bilingual drafts, valid keys, hard enough, and in the master bank`, () => {
      const rows = gridToDrafts(readXlsxSheets(readFileSync(dir + file))[0]!.rows);
      assert.ok(rows.length > 0, 'no rows');
      for (const [i, d] of rows.entries()) {
        const at = `${file} row ${i + 2}`;
        assert.match(d.taskCode, /^(PEOPLE|PROCESS|BUSINESS)-\d+$/, `${at}: taskCode`);
        assert.ok(['predictive', 'agile', 'hybrid'].includes(d.approach), `${at}: approach`);
        assert.ok(['medium', 'hard'].includes(d.difficulty), `${at}: difficulty must be medium or hard`);
        assert.equal(d.aiAssisted, true, `${at}: aiAssisted must be TRUE`);
        assert.ok(d.stem && d.stemAr, `${at}: stem and stemAr`);
        assert.ok(d.explanation?.whyCorrect && d.explanationAr?.whyCorrect, `${at}: whyCorrect and whyCorrectAr`);
        assert.ok(d.options.length >= 4, `${at}: at least four options`);
        for (const o of d.options) assert.ok(o.text && o.textAr && o.rationale && o.rationaleAr, `${at}: every option needs text and rationale in both languages`);
        const keys = d.options.filter((o: Json) => o.isCorrect).length;
        if (d.type === 'single') assert.equal(keys, 1, `${at}: single needs one key`);
        else if (d.type === 'multiple') assert.ok(keys >= 2 && keys < d.options.length, `${at}: multiple needs two or more keys`);
        else if (d.type === 'ordering' || d.type === 'matching') assert.equal(keys, 0, `${at}: ${d.type} keeps its key in the order or match columns`);
        if (d.type === 'matching') assert.ok(d.options.every((o: Json) => o.match && o.matchAr), `${at}: every match in both languages`);
        assert.ok(bankStems.has(norm(d.stem)), `${at}: not found in content/pmp-question-bank-complete.xlsx`);
      }
      const hard = rows.filter((d) => d.difficulty === 'hard').length;
      assert.ok(hard / rows.length >= 0.6, `${file}: only ${hard}/${rows.length} hard`);
      const stems = rows.map((d) => norm(d.stem));
      assert.equal(new Set(stems).size, stems.length, `${file}: repeated stem`);
    });
  }
});

// The longest option should not give the answer away. On 23 December 2026 a student noticed
// that the correct option was usually the longest; from the 24 December batch on, no
// single-answer question may have a correct option 20% longer than every distractor, and the
// correct option may be the longest in at most a quarter of a batch's single-answer questions.
// A -revise file updates live questions matched by stem, so each row must match a published
// question in the master bank (with its public code) and be identical to that bank row.
const clearlyLongest = (d: Json) => {
  const key = d.options.find((o: Json) => o.isCorrect);
  const others = d.options.filter((o: Json) => !o.isCorrect).map((o: Json) => String(o.text).length);
  return { longest: String(key.text).length > Math.max(...others), clearly: String(key.text).length >= 1.2 * Math.max(...others) };
};
const revises = existsSync(dir) ? readdirSync(dir).filter((f) => /^\d{4}-\d{2}-\d{2}-revise\.xlsx$/.test(f)).sort() : [];

describe('option length balance and revise files', () => {
  const grid = readXlsxSheets(readFileSync(`${ROOT}content/pmp-question-bank-complete.xlsx`))[0]!.rows;
  const head = grid[0]!.map(String);
  const bankRows = grid.slice(1).map((r) => Object.fromEntries(head.map((h, i) => [h, r[i] ?? null])));
  const bankByStem = new Map(bankRows.map((r) => [norm(String(r.stem)), r]));

  for (const file of files.filter((f) => f >= '2026-12-24.xlsx')) {
    it(`${file}: the correct option does not stand out by length`, () => {
      const singles = gridToDrafts(readXlsxSheets(readFileSync(dir + file))[0]!.rows).filter((d) => d.type === 'single');
      for (const d of singles) assert.ok(!clearlyLongest(d).clearly, `${file}: correct option clearly longest in "${String(d.stem).slice(0, 60)}"`);
      const longest = singles.filter((d) => clearlyLongest(d).longest).length;
      assert.ok(longest <= Math.ceil(singles.length / 4), `${file}: correct option is the longest in ${longest}/${singles.length}`);
    });
  }

  for (const file of revises) {
    it(`${file}: every row updates a published bank question, matches the bank and is balanced`, () => {
      const g = readXlsxSheets(readFileSync(dir + file))[0]!.rows;
      assert.deepEqual(g[0]!.map(String), head, `${file}: headers differ from the bank`);
      const drafts = gridToDrafts(g);
      assert.ok(drafts.length > 0, 'no rows');
      for (const [i, r] of g.slice(1).entries()) {
        const at = `${file} row ${i + 2}`;
        const row = Object.fromEntries(head.map((h, j) => [h, r[j] ?? null]));
        const b = bankByStem.get(norm(String(row.stem)));
        assert.ok(b, `${at}: stem matches no question in the bank, so it would be published as a new question`);
        assert.ok(b.publicCode && b.workflowState === 'published', `${at}: matches ${b.publicCode ?? 'a row without a public code'} (${b.workflowState}), not a published question`);
        for (const h of head) assert.equal(String(row[h] ?? ''), String(b[h] ?? ''), `${at}: ${h} differs from the bank row`);
        const d = drafts[i]!;
        for (const o of d.options) assert.ok(o.text && o.textAr && o.rationale && o.rationaleAr, `${at}: every option needs text and rationale in both languages`);
        if (d.type === 'single') {
          assert.equal(d.options.filter((o: Json) => o.isCorrect).length, 1, `${at}: one key`);
          assert.ok(!clearlyLongest(d).clearly, `${at}: correct option is still clearly the longest`);
        }
      }
    });
  }
});

// The counts people read (README, DEPLOY and the bank's own "Read me" sheet) must
// match the bank. Before 19 December 2026 the "Read me" sheet still said 840
// questions and 702 AI-assisted rows after two daily batches had been added.
describe('question bank counts in the docs', () => {
  const sheets = readXlsxSheets(readFileSync(`${ROOT}content/pmp-question-bank-complete.xlsx`));
  const bank = gridToDrafts(sheets[0]!.rows);
  const total = bank.length;
  const ai = bank.filter((d) => d.aiAssisted === true).length;
  const types = new Map<string, number>();
  for (const d of bank) types.set(d.type, (types.get(d.type) ?? 0) + 1);
  const cases = (sheets.find((s) => s.name === 'Case studies')?.rows ?? []).slice(1).filter((r) => r.some((c) => String(c ?? '').trim())).length;
  const flat = (s: string) => s.replace(/\s+/g, ' ');

  it('README states the bank total, the per-type counts and the AI-assisted count', () => {
    const readme = flat(readFileSync(`${ROOT}README.md`, 'utf8'));
    assert.ok(readme.includes(`pmp-question-bank-complete.xlsx\`: ${total} questions`), `README should say ${total} questions`);
    for (const [type, n] of types) assert.ok(readme.includes(`${type} ${n}`), `README should say "${type} ${n}"`);
    assert.ok(readme.includes(`${ai} rows are AI-assisted`), `README should say ${ai} AI-assisted rows`);
    assert.ok(readme.includes(`(${total} valid, 0 invalid`), `README import line should say ${total} valid`);
    assert.ok(readme.includes(`question bank (${total} rows)`), `README limits section should say ${total} rows`);
  });

  it('DEPLOY states the bank total, the case studies and the AI-assisted count', () => {
    const deploy = flat(readFileSync(`${ROOT}DEPLOY.md`, 'utf8'));
    assert.ok(deploy.includes(`(${total} questions, ${cases} case studies;`), `DEPLOY should say ${total} questions, ${cases} case studies`);
    assert.ok(deploy.includes(`${ai} rows are AI-assisted`), `DEPLOY should say ${ai} AI-assisted rows`);
  });

  it('the "Read me" sheet summary matches the Questions sheet', () => {
    const readMe = (sheets.find((s) => s.name === 'Read me')?.rows ?? []).map((r) => String(r[0] ?? ''));
    assert.ok(readMe.length > 0, 'no Read me sheet');
    assert.ok(readMe[0]!.includes(`${total} questions and ${cases} case studies`), `Read me line 1: ${readMe[0]}`);
    const typeLine = readMe.find((l) => l.startsWith('Types: ')) ?? '';
    for (const [type, n] of types) assert.ok(typeLine.includes(`${type} ${n}`), `Read me types line should say "${type} ${n}"`);
    assert.ok(readMe.some((l) => l.startsWith(`aiAssisted = TRUE on ${ai} rows`)), `Read me should say aiAssisted = TRUE on ${ai} rows`);
    const latest = readMe.filter((l) => /Now \d+ questions\./.test(l)).pop();
    if (latest) assert.ok(latest.includes(`Now ${total} questions.`), `last dated Read me line should say Now ${total} questions`);
  });
});
