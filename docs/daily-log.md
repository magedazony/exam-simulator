# Daily improvement log

One line per daily run: questions added and the one improvement made.

- 2026-12-17: 15 original bilingual questions (11 hard, 4 medium; 2 multiple-response, 1 ordering) for the least-covered tasks, also in `content/daily/2026-12-17.xlsx`. Improvement: new test `packages/api/test/daily-batches.test.ts` checks every daily batch reads like the admin Import reads it, is complete in both languages with valid keys, has no easy questions and at least 60% hard, and is also in the master bank; fixed the admin Import help, which named a non-existent column `rationaleFFAr` and left out `learningObjectiveAr`.
