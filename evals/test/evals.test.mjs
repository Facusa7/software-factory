// Checks the evals themselves, without Claude: good work passes, and each bad piece of work is caught
// by the check that is meant to catch it.
import assert from 'node:assert/strict';
import { mkdtempSync, readdirSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { grade } from '../lib/grade.mjs';
import { summarise } from '../lib/summary.mjs';
import { evals, runTrial } from '../lib/trial.mjs';
import { work } from './work.mjs';

const claude = fileURLToPath(new URL('fake-claude.mjs', import.meta.url));

test('every case has scripted work', () => assert.deepEqual(readdirSync(join(evals, 'cases')).sort(), Object.keys(work).sort()));

describe('grading', { concurrency: 4 }, () => {
  for (const [name, variants] of Object.entries(work))
    for (const [variant, { fails }] of Object.entries(variants))
      test(`${name}: ${variant}`, async () => {
        const spec = { name, ...JSON.parse(readFileSync(join(evals, 'cases', name, 'case.json'), 'utf8')) };
        const folder = mkdtempSync(join(tmpdir(), 'trial-'));
        try {
          const result = grade(spec, await runTrial(spec, folder, { claude, minutes: 1, env: { EVAL_WORK: `${name}/${variant}` } }));
          const failed = result.checks.filter(check => !check.passed);
          if (!fails) return assert.deepEqual(failed, []);
          assert.ok(failed.some(check => check.name === fails), `Not caught. Failed instead: ${JSON.stringify(failed)}`);
          assert.equal(result.passed, failed.every(check => check.level === 'should'));
        } finally {
          rmSync(folder, { recursive: true, force: true });
        }
      });
});

test('the summary shows failures and what got worse', () => {
  const trial = passed => ({ passed, cost: 0.5, seconds: 60, checks: [{ level: 'must', name: 'works', passed, detail: 'why' }] });
  const text = summarise([{ name: 'a', trials: [trial(true), trial(false)] }], { baseline: [{ name: 'a', trials: [trial(true)] }] });
  assert.match(text, /1\/2 trials passed/);
  assert.match(text, /\$1\.00/);
  assert.match(text, /1\/1 \*\*worse\*\*/);
  assert.match(text, /\*\*a\*\* #2, works: why/);
});
