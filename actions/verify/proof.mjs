// Compares the results of the checks before and after the change with the criteria in the spec.
// Usage: node proof.mjs <work folder> <proof folder> <number of screenshots> <changed test files>
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const [work, proof, screenshots, helpers] = process.argv.slice(2);
const read = name => readFileSync(join(work, name), 'utf8');

/** Lines of "passed<tab>name" or "failed<tab>name", by the criteria that the name mentions. */
function results(name) {
  const byCriterion = new Map();
  for (const line of read(name).split('\n').filter(Boolean)) {
    const [outcome, ...rest] = line.split('\t');
    for (const [, number] of rest.join(' ').matchAll(/(?<![A-Za-z])AC[-_ ]?(\d+)/gi)) {
      const id = `AC-${Number(number)}`;
      byCriterion.set(id, [...(byCriterion.get(id) ?? []), outcome === 'passed']);
    }
  }
  return id => {
    const outcomes = byCriterion.get(id);
    return outcomes ? (outcomes.every(Boolean) ? 'Passed' : 'Failed') : 'Did not run';
  };
}

const criteria = new Map();
for (const [, id, text] of read('spec.md').matchAll(/^\s*(?:[-*|]\s+|#+\s+|\d+\.\s+)?\*{0,2}(AC-\d+)\b[:.]?\*{0,2}[:.]?\s*(.*)$/gm))
  if (!criteria.has(id)) criteria.set(id, text);
const kinds = JSON.parse(read('checks.json')).criteria ?? {};
const before = results('before.tsv'), after = results('after.tsv');

const cell = text => String(text).replace(/[\r\n]+/g, ' ').replace(/\|/g, '\\|');
const short = text => text.length > 220 ? text.slice(0, 217) + '...' : text;
const rows = [], problems = [], manual = [];
for (const [id, text] of criteria) {
  const { kind, how } = kinds[id] ?? {};
  const row = [`**${id}** ${short(text)}`];
  if (kind === 'manual') {
    row.push('-', '-', '**Check by hand**');
    manual.push(`- **${id}**: ${cell(how || 'The checks do not say how.')}`);
  } else {
    const was = before(id), is = after(id);
    let verdict = 'Proven';
    if (kind !== 'new' && kind !== 'unchanged') verdict = 'No check';
    else if (is !== 'Passed') verdict = is === 'Failed' ? 'Does not work' : 'Not proven: the check did not run';
    else if (kind === 'new' && was === 'Passed') verdict = 'Not proven: it passed before the change too';
    else if (was === 'Did not run') verdict = 'Not proven: the check did not run on the old code';
    else if (kind === 'unchanged' && was === 'Failed') verdict = 'Not proven: it failed before the change too';
    if (verdict !== 'Proven') problems.push(id);
    row.push(was, is, verdict === 'Proven' ? (kind === 'new' ? 'Works now' : 'Still works') : `**${verdict}**`);
  }
  rows.push(`| ${row.map(cell).join(' | ')} |`);
}

const tested = criteria.size - manual.length;
const proven = criteria.size > 0 && !problems.length;
const lines = [];
if (!criteria.size) lines.push('The spec has no numbered criteria, so nothing could be proven.');
else {
  lines.push(`**${tested - problems.length} of ${criteria.size} criteria proven by tests${manual.length ? `, ${manual.length} to check by hand` : ''}.** ` +
    'The tests were written from the approved plan before the code, and run on the old and the new code.',
    '', '| What was agreed | Before | After | Result |', '|---|---|---|---|', ...rows);
}
if (manual.length) lines.push('', '**To check by hand:**', ...manual);
if (Number(screenshots)) lines.push('', `The run has ${screenshots} screenshot(s) of the new version, in \`factory-screenshots\`.`);
if (helpers) lines.push('', 'The build also changed these existing test files, which the checks may use. Look at them in the review:', ...helpers.split('\n').map(file => `- \`${file}\``));
writeFileSync(join(proof, 'proof.md'), lines.join('\n') + '\n');
writeFileSync(join(proof, 'verdict'), proven ? 'proven\n' : 'unproven\n');
