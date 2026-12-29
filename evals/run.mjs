#!/usr/bin/env node
// Usage: node evals/run.mjs [--case <pattern>] [--trials 1] [--jobs 3] [--model <name>] [--claude <path>]
//        [--baseline <results.json>] [--results <folder>]
// Needs Linux, Node 24, git, jq and a Claude credential in the environment. Every trial uses Claude.
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { grade } from './lib/grade.mjs';
import { summarise } from './lib/summary.mjs';
import { evals, runTrial } from './lib/trial.mjs';

const { values: options } = parseArgs({ options: {
  case: { type: 'string', default: '.' }, trials: { type: 'string', default: '1' }, jobs: { type: 'string', default: '3' },
  model: { type: 'string', default: '' }, claude: { type: 'string', default: 'claude' }, baseline: { type: 'string' },
  results: { type: 'string', default: join(evals, 'results', new Date().toISOString().replace(/[:.]/g, '-')) }
} });
const trials = Number(options.trials), jobs = Number(options.jobs);
if (!(trials >= 1 && jobs >= 1)) throw new Error('--trials and --jobs must be at least 1.');
const names = readdirSync(join(evals, 'cases')).filter(name => new RegExp(options.case).test(name));
if (!names.length) throw new Error(`No case matches ${options.case}.`);

if (options.claude.includes('/')) options.claude = resolve(options.claude);
const root = resolve(options.results);
const results = names.map(name => ({ name, trials: [] }));
const queue = results.flatMap(result => Array.from({ length: trials }, (_, i) => ({ result, i })));

await Promise.all(Array.from({ length: jobs }, async () => {
  for (let next; (next = queue.shift());) {
    const { result, i } = next;
    const spec = { name: result.name, ...JSON.parse(readFileSync(join(evals, 'cases', result.name, 'case.json'), 'utf8')) };
    const folder = join(root, result.name, String(i + 1));
    mkdirSync(folder, { recursive: true });
    try {
      result.trials[i] = grade(spec, await runTrial(spec, folder, options));
    } catch (error) {
      result.trials[i] = { passed: false, checks: [], cost: null, seconds: null, error: error.message };
    }
    console.log(`${result.trials[i].passed ? 'pass' : 'FAIL'}  ${result.name} #${i + 1}`);
  }
}));

const baseline = options.baseline && JSON.parse(readFileSync(options.baseline, 'utf8')).results;
const summary = summarise(results, { model: options.model, baseline });
writeFileSync(join(root, 'results.json'), JSON.stringify({ model: options.model, results }, null, 2));
writeFileSync(join(root, 'summary.md'), summary);
console.log('\n' + summary);
process.exitCode = results.every(result => result.trials.every(trial => trial.passed)) ? 0 : 1;
