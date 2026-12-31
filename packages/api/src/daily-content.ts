// Loads the daily question batches (content/daily/YYYY-MM-DD.xlsx) at start-up:
// each file not loaded before is read the way the admin Import screen reads it,
// imported through the same /admin/imports route (validation, duplicate checks,
// near-duplicate warnings) and published, in the name of the first active
// administrator. The owner asked for daily questions to go live without manual
// imports; the questions stay marked AI-assisted, and staff can still edit or
// withdraw any of them in the admin panel.

import { readFileSync, readdirSync, existsSync } from 'node:fs';
import type { ApiStore } from './api-store.ts';
import type { AdminRoute } from './admin.ts';
import { readXlsxSheets } from './xlsx.ts';

type Json = Record<string, unknown>;

/** The admin page's own sheet reader, so the server reads a file exactly like the Import screen. */
export function gridReader(adminPage: string): (grid: unknown[][]) => Json[] {
  const start = adminPage.indexOf('function gridToDrafts');
  const end = adminPage.indexOf('/** Case studies from a sheet');
  if (start < 0 || end < start) throw new Error('gridToDrafts not found in the admin page');
  return new Function(adminPage.slice(start, end) + '; return gridToDrafts;')() as (grid: unknown[][]) => Json[];
}

export async function loadDailyBatches(opts: {
  store: ApiStore;
  dir: string;
  adminPage: string;
  importRoute: AdminRoute;
  log: (entry: Json) => void;
  /** Problems a person must fix (Render shows these in the service log). */
  logError?: (message: string) => void;
}): Promise<Array<{ file: string; summary: unknown; loaded: boolean }>> {
  const { store, dir } = opts;
  if (!existsSync(dir)) return [];
  // YYYY-MM-DD.xlsx adds new questions; YYYY-MM-DD-revise.xlsx replaces existing questions (matched by
  // stem) with an improved version, e.g. rebalanced options, and publishes it. A -revise row never creates
  // a question: one worded almost like an existing question (a typo) is rejected, one like nothing in this
  // database (a bank it was never loaded from) is skipped, and one that moves the answer key is rejected.
  // YYYY-MM-DD-extra.xlsx is a second batch of new questions on the same day (loaded like YYYY-MM-DD.xlsx).
  const files = readdirSync(dir).filter((f) => /^\d{4}-\d{2}-\d{2}(-revise|-extra)?\.xlsx$/.test(f)).sort();
  if (files.length === 0) return [];
  const done = new Set((await store.dailyBatchesLoaded()));
  const todo = files.filter((f) => !done.has(f));
  if (todo.length === 0) return [];
  const actor = await store.dailyBatchActor();
  if (!actor) { opts.log({ message: 'daily batches waiting: no active administrator yet', files: todo }); return []; }
  const read = gridReader(opts.adminPage);
  const out: Array<{ file: string; summary: unknown; loaded: boolean }> = [];
  for (const file of todo) {
    const rows = read(readXlsxSheets(readFileSync(dir + file))[0]!.rows);
    const reply = await opts.importRoute.handler({
      params: {}, query: new URLSearchParams(), ip: '127.0.0.1', language: 'en',
      roles: ['administrator'],
      claims: { sub: actor, sid: 'daily-batch', roles: ['administrator'], exp: 0, mfa: true },
      body: { rows, commit: true, publishNow: true, reviewedConfirmed: true, originalityDeclared: true, updateExisting: file.endsWith('-revise.xlsx'), updateOnly: file.endsWith('-revise.xlsx') },
    });
    const body = (reply.body ?? {}) as Json;
    const summary = (body.summary ?? null) as Json | null;
    // A batch with a row that did not import or publish is not recorded as loaded:
    // the problem goes to the error log, and once the file is fixed the next start-up
    // imports the missing rows (rows already in the bank are skipped as duplicates).
    const problems = [
      ...((body.rows ?? []) as Array<{ row: number; status: string; errors: Array<{ field: string; message: string }> }>)
        .filter((r) => r.status === 'invalid')
        .map((r) => `sheet row ${r.row + 1}: ${r.errors.map((e) => `${e.field} ${e.message}`).join('; ')}`),
      ...((body.publishFailed ?? []) as Json[]).map((f) => `not published: ${JSON.stringify(f).slice(0, 200)}`),
    ];
    // A database with no questions at all (a fresh install) has nothing to revise: wait quietly.
    if (file.endsWith('-revise.xlsx') && summary && Number(summary.updated ?? 0) === 0 && await store.questionCount() === 0) {
      opts.log({ message: 'revise batch waiting: the bank is empty', file });
      out.push({ file, summary, loaded: false });
      continue;
    }
    if (reply.status !== 200 || !summary || problems.length > 0) {
      const why = problems.length ? problems.slice(0, 20).join(' | ') : `import answered ${reply.status}`;
      (opts.logError ?? ((m: string) => console.error(m)))(`daily batch ${file} not complete, will retry at next start-up: ${why}`);
      opts.log({ message: 'daily batch incomplete', file, summary });
      out.push({ file, summary, loaded: false });
      continue;
    }
    await store.markDailyBatchLoaded(file, summary);
    opts.log({ message: 'daily batch loaded', file, summary });
    out.push({ file, summary, loaded: true });
  }
  return out;
}
