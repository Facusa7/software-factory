// Says what is wrong with the checks before anything is built: one line for each problem, or nothing.
// Usage: node early.mjs <folder with spec.md, checks.json and before.tsv> [suite: the project can run all its tests]
import { readWork } from './criteria.mjs';

const { criteria, kinds, results } = readWork(process.argv[2]);
const before = results('before.tsv');

if (!criteria.size) console.log('- The spec has no numbered criteria.');
for (const id of criteria.keys()) {
  const { kind, how } = kinds[id] ?? {};
  const was = before(id);
  if (kind === 'manual') {
    if (!how) console.log(`- ${id} is to be checked by hand, but \`checks.json\` does not say how.`);
  } else if (kind === 'suite') {
    if (process.argv[3] !== 'suite') console.log(`- ${id} is \`suite\`, but this project has no \`.github/factory/run-all.sh\`. Make it \`manual\`, and say how to check it.`);
  } else if (kind !== 'new' && kind !== 'unchanged') console.log(`- ${id} has no kind in \`checks.json\`.`);
  else if (was === 'Did not run') console.log(`- ${id} has no test that ran. The name of a test has to contain "${id}" itself; a range such as "AC-1 to AC-9" does not count.`);
  else if (kind === 'new' && was === 'Passed') console.log(`- ${id} is \`new\`, but its test already passes on the old code, so it proves nothing.`);
  else if (kind === 'unchanged' && was === 'Failed') console.log(`- ${id} is \`unchanged\`, but its test fails on the old code.`);
}
