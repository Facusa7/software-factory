const share = (part, all) => `${part}/${all}`;

/** Markdown for a set of results: [{ name, trials: [{ passed, checks, cost, seconds, error }] }]. */
export function summarise(results, { model, baseline } = {}) {
  const trials = results.flatMap(result => result.trials);
  const cost = trials.reduce((sum, trial) => sum + (trial.cost ?? 0), 0);
  const before = new Map((baseline ?? []).map(result => [result.name, result]));
  const rate = result => result.trials.filter(trial => trial.passed).length / result.trials.length;
  const text = [`# Factory evals`, '',
    `**${share(trials.filter(trial => trial.passed).length, trials.length)} trials passed.** Model: ${model || 'account default'}. Estimated cost: $${cost.toFixed(2)}.`, '',
    `| Case | Passed | Process checks |${baseline ? ' Before |' : ''} Minutes |`, `|---|---|---|${baseline ? '---|' : ''}---|`];
  for (const result of results) {
    const process = result.trials.flatMap(trial => trial.checks.filter(check => check.level === 'should'));
    const old = before.get(result.name);
    const seconds = result.trials.reduce((sum, trial) => sum + (trial.seconds ?? 0), 0) / result.trials.length;
    text.push(`| ${result.name} | ${share(result.trials.filter(trial => trial.passed).length, result.trials.length)} | ${process.length ? share(process.filter(check => check.passed).length, process.length) : '-'} |` +
      (baseline ? ` ${old ? share(old.trials.filter(trial => trial.passed).length, old.trials.length) + (rate(result) < rate(old) ? ' **worse**' : '') : 'new'} |` : '') + ` ${(seconds / 60).toFixed(1)} |`);
  }
  const failures = results.flatMap(({ name, trials }) => trials.flatMap((trial, i) => trial.error
    ? [{ name, i, level: 'must', check: 'the trial could run', detail: trial.error }]
    : trial.checks.filter(check => !check.passed).map(check => ({ name, i, level: check.level, check: check.name, detail: check.detail }))));
  for (const [level, title] of [['must', 'Failed'], ['should', 'Process checks that failed']]) {
    const list = failures.filter(failure => failure.level === level);
    if (list.length) text.push('', `## ${title}`, '', ...list.map(({ name, i, check, detail }) => `- **${name}** #${i + 1}, ${check}: ${detail.replace(/\s+/g, ' ').replace(/<!--/g, '&lt;!--').slice(0, 300)}`));
  }
  return text.join('\n') + '\n';
}
