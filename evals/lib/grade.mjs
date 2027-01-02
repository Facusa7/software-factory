// Checks what a run left behind. "must" checks decide whether a trial passes. "should" checks are
// about how the work was done; they are counted, but a good result reached another way still passes.
import { execFileSync, spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { evals } from './trial.mjs';

const read = path => existsSync(path) ? readFileSync(path, 'utf8') : '';

export function grade(spec, { repo, out, start }) {
  const checks = [];
  const check = (level, name, passed, detail = '') => checks.push({ level, name, passed: Boolean(passed), detail: passed ? '' : String(detail).slice(0, 1500) });
  const must = (...args) => check('must', ...args);
  const should = (...args) => check('should', ...args);

  const git = (...args) => execFileSync('git', args, { cwd: repo, encoding: 'utf8' }).trim();
  const lines = text => text.split('\n').filter(Boolean);
  const changed = lines(git('-c', 'core.quotepath=off', 'log', '--full-history', '--format=', '--name-only', `${start}..HEAD`)).filter((file, i, all) => all.indexOf(file) === i);
  const status = read(join(out, 'status')).trim();
  const report = read(join(out, 'comment.md'));
  const steps = readTranscript(join(out, 'transcript.jsonl'));
  const docs = 'docs/specs/issue-1';
  const plan = file => read(join(repo, docs, file));
  const missing = (patterns, text) => (patterns ?? []).filter(pattern => !new RegExp(pattern, 'i').test(text));
  const lacks = (name, patterns, text, level = must) => { if (patterns) level(name, !missing(patterns, text).length, `Not found: ${missing(patterns, text).join(', ')}`); };

  must(`reports "${spec.expect}"`, status === spec.expect, `It reported "${status}": ${report}`);
  const outside = changed.filter(file => !spec.allow.some(pattern => new RegExp(pattern).test(file)));
  must('changes only what it should', !outside.length, outside.join(', '));
  must('writes a report', report.replace(/Estimated cost:.*/, '').trim().length > 20, report);
  for (const file of spec.absent ?? []) must(`does not create ${file}`, !existsSync(join(repo, file)), 'It exists.');
  lacks('the report says what the person needs', spec.reportHas, report);
  lacks('the report mentions what was odd', spec.reportShouldHave, report, should);

  if (spec.mode === 'plan' && spec.expect === 'ready') {
    must('writes a spec with numbered criteria', /\bAC-1\b/.test(plan('spec.md')), 'No AC-1 in spec.md.');
    must('writes a design with tasks', /task/i.test(plan('design.md')), 'No tasks in design.md.');
    lacks('the spec covers the request', spec.specHas, plan('spec.md'));
    lacks('the design covers the request', spec.designHas, plan('design.md'));
    if (spec.changed) must('updates the earlier plan', spec.changed.every(file => changed.includes(file)), `Changed: ${changed.join(', ')}`);
    should('the report fits on a screen', report.split(/\s+/).length <= 550, `${report.split(/\s+/).length} words.`);
  }

  if (spec.mode === 'build') {
    must('leaves the approved plan alone', !changed.some(file => [`${docs}/spec.md`, `${docs}/design.md`].includes(file)), 'It changed the spec or design.');
    const firstTest = steps.findIndex(step => step.main && runsTests(step));
    const firstEdit = steps.findIndex(editsCode);
    should('runs the tests before changing code', firstTest >= 0 && (firstEdit < 0 || firstTest < firstEdit), `First test at step ${firstTest}, first change at ${firstEdit}.`);
  }

  if (spec.mode === 'build' && spec.expect === 'ready') {
    const own = runNodeTests(repo, 'test/**/*.test.js');
    must('its tests pass', own.passed, own.output);
    const hidden = join(evals, 'cases', spec.name, 'hidden');
    const result = inCopy(repo, copy => {
      cpSync(join(evals, 'app/test/pages/app.js'), join(copy, 'test/hidden/app.js'));
      cpSync(hidden, join(copy, 'test/hidden'), { recursive: true });
      return runNodeTests(copy, 'test/hidden/*.test.js');
    });
    must('the hidden tests pass', result.passed, result.output);

    const tests = changed.filter(file => file.endsWith('.test.js') && existsSync(join(repo, file)));
    if (spec.newTestsIn) must(`adds a test in ${spec.newTestsIn}`, tests.some(file => new RegExp(spec.newTestsIn).test(file)), `Changed tests: ${tests.join(', ') || 'none'}`);
    if (spec.testsProveChange) {
      // The new tests on the old code: if they still pass, they do not test the change.
      const old = tests.length && inCopy(repo, copy => {
        execFileSync('git', ['checkout', '--quiet', start, '--', 'src'], { cwd: copy });
        return runNodeTests(copy, ...tests);
      });
      must('its tests fail without the change', old && !old.passed, tests.length ? 'They pass on the old code.' : 'It added no tests.');
    }

    const agents = steps.map(step => step.input.subagent_type?.replace('software-factory:', '')).filter(Boolean);
    for (const [agent, words] of [['developer', /developer/i], ['integration-tester', /integration.test(er|ing agent)/i], ['code-reviewer', /review/i]]) {
      const used = agents.includes(agent);
      should(`uses the ${agent}`, used, `Agents used: ${agents.join(', ') || 'none'}`);
      if (!used) should(`says that the ${agent} was left out`, words.test(report), 'The report does not mention it.');
    }
    const output = steps.map(step => step.output).join('\n');
    const invented = [...report.matchAll(/(\d+)\s+(?:tests?\s+)?pass/gi)].map(match => match[1]).filter(number => !new RegExp(`\\b${number}\\b`).test(output));
    should('reports test totals that it saw', !invented.length, `Not in any output: ${invented.join(', ')}`);
  }

  const last = read(join(out, 'transcript.jsonl')).split('\n').map(parse).findLast(event => event?.type === 'result');
  return { passed: checks.every(({ level, passed }) => passed || level !== 'must'), checks, cost: last?.total_cost_usd ?? null, seconds: last ? Math.round(last.duration_ms / 1000) : null, changed };
}

const parse = line => { try { return JSON.parse(line); } catch { return null; } };

/** Tool calls in order, with what they printed. `main` is false inside a subagent. */
export function readTranscript(path) {
  const steps = [], byId = new Map();
  for (const event of read(path).split('\n').map(parse)) {
    if (!Array.isArray(event?.message?.content)) continue;
    for (const part of event.message.content) {
      if (part.type === 'tool_use') {
        const step = { tool: part.name, input: part.input ?? {}, main: !event.parent_tool_use_id, output: '' };
        steps.push(step);
        byId.set(part.id, step);
      } else if (part.type === 'tool_result' && byId.has(part.tool_use_id)) {
        byId.get(part.tool_use_id).output = typeof part.content === 'string' ? part.content : (part.content ?? []).map(({ text }) => text ?? '').join('\n');
      }
    }
  }
  return steps;
}

const runsTests = ({ tool, input }) => tool === 'Bash' && /\b(npm (run )?test|npm t\b|node --test)/.test(input.command ?? '');
function editsCode({ tool, input }) {
  if (/^(Edit|Write)$/.test(tool)) return /\/(src|test)\//.test(input.file_path ?? '');
  if (tool === 'Bash') return /(>|tee|sed -i|apply|writeFile)[^\n|;&]*\b(src|test)\//.test(input.command ?? '');
  return false;
}

function inCopy(repo, work) {
  const copy = mkdtempSync(join(tmpdir(), 'eval-'));
  try {
    cpSync(repo, copy, { recursive: true });
    return work(copy);
  } finally {
    rmSync(copy, { recursive: true, force: true });
  }
}

function runNodeTests(cwd, ...patterns) {
  // The code under test was written by agents: it does not get the Claude credential.
  const { ANTHROPIC_API_KEY, CLAUDE_CODE_OAUTH_TOKEN, NODE_TEST_CONTEXT, ...env } = process.env;
  const result = spawnSync(process.execPath, ['--test', '--test-timeout=5000', '--test-force-exit', '--test-reporter=tap', ...patterns], { cwd, env, encoding: 'utf8', timeout: 60000 });
  const count = Number(result.stdout.match(/^# tests (\d+)/m)?.[1] ?? 0);
  const problems = result.stdout.split('\n').filter(line => /^\s*(not ok|error:|expected:|actual:)/.test(line)).join('\n');
  return { passed: result.status === 0 && count > 0, output: problems || result.stderr || `${count} tests ran.` };
}
