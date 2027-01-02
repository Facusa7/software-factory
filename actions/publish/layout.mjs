// Lays out what a person reads: a short summary and what needs their attention first, the evidence
// folded away. The agents only supply the pieces, because they do not keep to a length by themselves.
// Usage: node layout.mjs plan <spec.md> | node layout.mjs build | node layout.mjs unfinished | node layout.mjs headline
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { readCriteria } from '../verify/criteria.mjs';

const [mode, specFile] = process.argv.slice(2);
const { OUT, PROOF = '', NO_PROOF = '', CHECK = '' } = process.env;

function read(file, max = 10000) {
  let text;
  try { text = readFileSync(file, 'utf8'); } catch { return ''; }
  if (text.length > max) text = text.slice(0, max) + '...';
  // Hidden markers are how this workflow recognises its own plans, and folding is up to this script.
  text = text.replace(/\r\n/g, '\n').replace(/<!--/g, '&lt;!--').replace(/<(?=\/?(details|summary)\b)/gi, '&lt;').trim();
  return (text.match(/^\s*```/gm) ?? []).length % 2 ? text + '\n```' : text;
}
const words = text => text.split(/\s+/).filter(Boolean).length;
const fold = (title, text) => text && `<details>\n<summary>${title}</summary>\n\n${text}\n\n</details>`;
// Does not hide a problem that the first line leaves out.
const compared = (title, text) => /\*\*(Missing|Not true)\b/i.test(text) ? text : fold(title, text);
const join2 = parts => parts.filter(Boolean).join('\n\n');

/** Splits after whole paragraphs or list items. What does not fit is returned, never dropped. */
function split(text, limit) {
  const lines = text.split('\n'), starts = [0];
  let fenced = false;
  lines.forEach((line, i) => {
    if (i && !fenced && (!lines[i - 1].trim() || /^\s*([-*]|\d+\.)\s/.test(line))) starts.push(i);
    if (/^\s*```/.test(line)) fenced = !fenced;
  });
  const blocks = starts.map((start, i) => lines.slice(start, starts[i + 1]).join('\n'));
  let count = 0, end = 0;
  while (end < blocks.length && (!end || count + words(blocks[end]) <= limit)) count += words(blocks[end++]);
  // A heading belongs to what follows it.
  while (end > 1 && end < blocks.length && (!blocks[end - 1].trim() || /^#|:\**$/.test(blocks[end - 1].trim()))) end--;
  return [blocks.slice(0, end).join('\n').trim(), blocks.slice(end).join('\n').trim()];
}
const longer = rest => rest && '*This summary is longer than it should be. The rest is folded below.*';

const out = name => read(join(OUT, name));
const proof = (name, max) => PROOF && read(join(PROOF, name), max);
const check = name => CHECK && read(join(CHECK, name));
const spent = check('cost') || out('cost');
const cost = spent && `Estimated cost: $${spent}`;
const criteria = specFile ? readCriteria(read(specFile, 60000)) : new Map();

if (mode === 'headline') {
  console.log(NO_PROOF || proof('proof.md').split('\n')[0]);
} else if (mode === 'plan') {
  // More to decide on when more is agreed.
  const [summary, rest] = split(out('comment.md'), Math.min(400, Math.max(150, criteria.size * 20)));
  const [verdict, ...more] = out('check.md').split(/\n\s*\n/);
  const comparison = more.join('\n\n');
  console.log(join2([
    summary, longer(rest),
    verdict ? `**Compared with your issue:** ${verdict}` : '**The independent check did not finish.** Compare the plan with your issue yourself.',
    compared('The comparison', comparison),
    fold('The rest of the summary', rest),
    fold(`What will be tested (${criteria.size})`, [...criteria].map(([id, text]) => `- **${id}** ${text}`).join('\n').slice(0, 20000)),
    cost,
  ]));
} else {
  const done = mode === 'build';
  // The reason why a build is unfinished is never folded.
  const [summary, rest] = done ? split(out('comment.md'), 120) : [out('comment.md'), ''];
  const [verdict, ...comparison] = check('check.md').split(/\n\s*\n/);
  const [findings, more] = split(check('findings.md'), 150);
  const attention = [out('attention.md'), proof('attention.md')].filter(Boolean).join('\n');
  console.log(join2([
    summary, longer(rest),
    NO_PROOF || proof('proof.md'),
    attention ? `**${done ? 'Check before merging' : 'Also good to know'}**\n\n${attention}` : done && '**Check before merging:** nothing special.',
    done && (verdict ? `**Compared with your issue:** ${verdict}` : '**The final check did not finish.** Compare the change with your issue yourself.'),
    done && findings && `**Worth fixing, in that agent's opinion**\n\n${findings}\n\nTo have something fixed, comment \`/fix\` on the pull request, followed by what to change.`,
    done && fold('More to fix', more),
    done && compared('The comparison with your issue', comparison.join('\n\n')),
    fold('The rest of the summary', rest),
    fold('Result of each criterion', proof('table.md', 20000)),
    fold('Commands, reviews and cost', join2([out('details.md'), cost])),
    fold('What the tests do not cover', out('notes.md')),
  ]));
}
