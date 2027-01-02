// Compares the results of the checks before and after the change with the criteria in the spec.
// Usage: node proof.mjs <work folder> <proof folder> <number of screenshots> <changed test files> <all tests: passed, failed or empty>
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { readWork } from './criteria.mjs';

const [work, proof, screenshots, helpers, suite] = process.argv.slice(2);
const { criteria, kinds, results } = readWork(work);
const before = results('before.tsv'), after = results('after.tsv');

const cell = text => String(text).replace(/[\r\n]+/g, ' ').replace(/\|/g, '\\|');
const short = text => text.length > 220 ? text.slice(0, 217) + '...' : text;
const rows = [], problems = [], manual = [], searched = [];
for (const [id, text] of criteria) {
  const { kind, how, by } = kinds[id] ?? {};
  const row = [`**${id}** ${short(text)}`];
  if (kind === 'manual') {
    row.push('-', '-', '**Check by hand**');
    manual.push(`- Check ${id} by hand: ${cell(how || 'The checks do not say how.')}`);
  } else if (kind === 'suite' && suite === 'passed' && !helpers) {
    row.push('-', 'Passed', 'All tests pass, and no existing one was changed');
  } else if (kind === 'suite' && suite !== 'failed') {
    row.push('-', suite ? 'Passed' : '-', '**Check by hand**');
    manual.push(`- Check ${id} by hand: ${suite ? 'all tests pass, but the build changed some that already existed.' : 'this project cannot run all its tests here.'}`);
  } else if (kind === 'suite') {
    problems.push(id);
    row.push('-', 'Failed', '**Does not work**');
  } else {
    const was = before(id), is = after(id);
    let verdict = 'Proven';
    if (kind !== 'new' && kind !== 'unchanged') verdict = 'No check';
    else if (is !== 'Passed') verdict = is === 'Failed' ? 'Does not work' : 'Not proven: the check did not run';
    else if (kind === 'new' && was === 'Passed') verdict = 'Not proven: it passed before the change too';
    else if (was === 'Did not run') verdict = 'Not proven: the check did not run on the old code';
    else if (kind === 'unchanged' && was === 'Failed') verdict = 'Not proven: it failed before the change too';
    // Finding a word in a file says little about what the application does, so it is counted apart.
    if (verdict !== 'Proven') problems.push(id);
    else if (by === 'text') searched.push(id);
    row.push(was, is, verdict === 'Proven' ? (by === 'text' ? 'Only searched for in the files' : kind === 'new' ? 'Works now' : 'Still works') : `**${verdict}**`);
  }
  rows.push(`| ${row.map(cell).join(' | ')} |`);
}

const tested = criteria.size - manual.length - searched.length;
const proven = criteria.size > 0 && !problems.length && suite !== 'failed';
const table = rows => ['| What was agreed | Before | After | Result |', '|---|---|---|---|', ...rows].join('\n') + '\n';
const lines = [], attention = [];
if (!criteria.size) lines.push('The spec has no numbered criteria, so nothing could be proven.');
else lines.push(`${proven ? '✅' : '❌'} **${tested - problems.length} of ${criteria.size} criteria proven by tests${searched.length ? `, ${searched.length} only by searching the files` : ''}${manual.length ? `, ${manual.length} to check by hand` : ''}.**`);
if (problems.length) lines.push('', table(rows.filter((_, i) => problems.includes([...criteria.keys()][i]))));
if (suite === 'failed') lines.push('', "**The project's own tests fail on the new code.** The output is `full.log` in the run's `factory-proof` file.");
if (suite === 'passed') lines.push('', `All the project's tests pass on the new code${helpers ? '' : ', and no existing test was changed'}.`);
if (Number(screenshots)) lines.push('', `The run has ${screenshots} screenshot(s) of the new version, in \`factory-screenshots\`.`);
attention.push(...manual);
if (helpers) attention.push(`- The build changed existing test files, which the checks may use: ${helpers.split('\n').map(file => `\`${file}\``).join(', ')}.`);

// The person sees proof.md and attention.md at once, and table.md when they unfold it.
const write = (name, text) => writeFileSync(join(proof, name), text);
write('proof.md', lines.join('\n') + '\n');
write('attention.md', attention.map(line => line + '\n').join(''));
write('table.md', criteria.size ? 'The tests were written from the approved plan before the code, and run on the old and the new code.\n\n' + table(rows) : '');
write('verdict', proven ? 'proven\n' : 'unproven\n');
