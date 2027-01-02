// Runs one case once through the factory's real scripts, in a new repository made from the sample app.
import { spawn, execFileSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const evals = fileURLToPath(new URL('..', import.meta.url));
const factory = join(evals, '..');

export async function runTrial(spec, folder, { claude, model = '', minutes = 20, env = {} }) {
  const repo = join(folder, 'repo'), out = join(folder, 'out'), github = join(folder, 'github');
  for (const path of [repo, out, github]) mkdirSync(path, { recursive: true });
  cpSync(join(evals, 'app'), repo, { recursive: true });
  const files = join(evals, 'cases', spec.name, 'files');
  if (existsSync(files)) cpSync(files, repo, { recursive: true });

  const git = (...args) => execFileSync('git', args, { cwd: repo, encoding: 'utf8' }).trim();
  git('init', '--quiet', '-b', 'main');
  git('add', '--all');
  git('-c', 'user.name=eval', '-c', 'user.email=eval@example.test', 'commit', '--quiet', '-m', 'Add the reading list');
  const start = git('rev-parse', 'HEAD');

  const common = { ...process.env, ...env, OUT: out, ISSUE: '1', REPO: 'eval/reading-list' };
  if (spec.mode === 'plan') {
    writeFileSync(join(github, 'event.json'), JSON.stringify({ issue: spec.issue }));
    writeFileSync(join(github, 'comments.json'), JSON.stringify((spec.comments ?? []).map(({ login, body }) =>
      ({ user: { login, type: 'User' }, created_at: '2026-01-01T00:00:00Z', body }))));
    // tests/bin has a stand-in for the GitHub command.
    await run('bash', [join(factory, 'actions/run-agent/fetch-issue.sh')], repo, { ...common, FAKE: github,
      FAKE_PERMISSION: 'write', GITHUB_EVENT_PATH: join(github, 'event.json'), PATH: `${join(factory, 'tests/bin')}:${process.env.PATH}` });
  }
  await run('bash', [join(factory, 'actions/run-agent/run-agent.sh')], repo, { ...common, MODE: spec.mode, BRANCH: 'factory/issue-1',
    START: start, MINUTES: String(minutes), MODEL: model, MAX_BUDGET_USD: '', CLAUDE: claude });
  return { repo, out, start };
}

function run(command, args, cwd, env) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { cwd, env, stdio: ['ignore', 'ignore', 'pipe'] });
    let errors = '';
    child.stderr.on('data', data => { errors += data; });
    child.on('error', reject);
    child.on('close', code => code === 0 ? resolve() : reject(new Error(`${args[0]} ended with ${code}: ${errors.slice(-500)}`)));
  });
}
