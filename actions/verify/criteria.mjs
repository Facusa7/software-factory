// Reads the criteria of a spec, their kinds, and the results of the checks.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

export function readWork(folder) {
  const read = name => readFileSync(join(folder, name), 'utf8');
  return { criteria: readCriteria(read('spec.md')), kinds: JSON.parse(read('checks.json')).criteria ?? {}, results: name => results(read(name)) };
}

export function readCriteria(spec) {
  const criteria = new Map();
  for (const [, id, text] of spec.matchAll(/^\s*(?:[-*|]\s+|#+\s+|\d+\.\s+)?\*{0,2}(AC-\d+)\b[:.]?\*{0,2}[:.]?\s*(.*)$/gm))
    if (!criteria.has(id)) criteria.set(id, text);
  return criteria;
}

/** Lines of "passed<tab>name" or "failed<tab>name", by the criteria that the name mentions. */
function results(lines) {
  const byCriterion = new Map();
  for (const line of lines.split('\n').filter(Boolean)) {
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
