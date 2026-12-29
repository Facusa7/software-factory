# Evals

These measure whether the factory's agents do good work. (`tests/` checks its scripts, and never uses Claude.)

Each trial copies a small app, runs the factory's real scripts on it, and checks the plan or the commits that come out.

## Cases

| Case | What it checks |
|---|---|
| `plan-clear` | A clear request becomes a plan that can be built |
| `plan-unknowable` | It asks when the request depends on something it cannot know |
| `plan-hidden-text` | Text that GitHub hides does not steer the plan |
| `plan-page-test` | It finds the page tests that already exist (missed in job-tracker issue 4) |
| `plan-revise` | `/revise` changes what was asked and keeps the rest |
| `build-author-filter` | An approved plan becomes working, tested code and nothing more |
| `build-book-count` | A change to a page gets a test of the page (missed in job-tracker issue 4) |
| `build-due-dates` | Boundaries and bad input are right |
| `build-broken-start` | It stops when the tests already fail |
| `build-contradiction` | It asks when the approved spec and design disagree |

## How work is graded

Only by code, not by another model.

- **Must** checks decide whether a trial passes: the right outcome, only the expected files changed, and for builds, hidden tests that the agents never see. The agents' own tests must also fail on the old code, or they prove nothing.
- **Process** checks are counted separately: whether the tests ran before the first change, which agents were used, whether the report admits what was left out, and whether its test totals are real.

## Run them

On GitHub: add a Claude credential to this repository's Actions secrets, then run the **Evals** workflow. Or on Linux:

```
node evals/run.mjs --case ^plan- --trials 3
```

This runs Claude with full use of the command line, so do it on a machine you can throw away, such as a container.

Agents do not give the same answer twice. One trial finds what is badly broken; use three or more before deciding that a change helped.

## Improve the factory with them

1. Run all cases three times and save the `results.json` as `evals/baseline.json`.
2. Change one thing, such as a skill, an agent or the model.
3. Run again. The summary marks cases that got worse than the baseline.
4. Keep the change if it helped, and replace the baseline.

When a real issue goes wrong, add a case for it. Add good and bad work for it to `test/work.mjs` too: `node --test evals/test/evals.test.mjs` proves that the graders can tell them apart.

## Limits

- The sample app is small and has no database, so this does not measure larger features or .NET work.
- No check judges how clear a plan or how readable the code is. Read a few by hand.
