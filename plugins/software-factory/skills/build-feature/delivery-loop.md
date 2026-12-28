# Delivery loop

How one approved slice goes from design to commit. `build-feature` runs it once or a few times; `build-app` runs it for every slice.

You are the coordinator. Hand the work to the named agents, check their results yourself, and keep the user's decisions with the user.

## Briefing agents

Agents start with no knowledge of this conversation. Give each one:

- the absolute path of the repository
- the paths of the spec and design, and which slice, task or ACs are in scope
- the user's decisions that affect it

Tell reviewers and the tester where the spec and diff are, and nothing about how the code was written or whether you think it is right. Their value is that they have not heard the case for it.

Only one agent may write files at a time. Reviewers can run in parallel with each other.

## Steps for each slice

1. **Build.** Give `software-factory:developer` one task at a time, in the design's order.
2. **Check.** After each task, run the build and tests yourself. An agent's report is a claim until you have seen the output.
3. **Integration tests.** When the slice's tasks are done, give `software-factory:integration-tester` the slice's ACs.
4. **Stage.** Look at `git status` first. Make sure build output, local databases and secrets are ignored, then stage the slice so that new files appear in `git diff --cached`.
5. **Review.** Run `software-factory:code-reviewer` on `git diff --cached`. In parallel, run `software-factory:security-reviewer` if the slice touches authentication, authorization, user input, personal data, files, secrets or dependencies.
6. **Fix.** Send product bugs and blocking findings to `software-factory:developer`, and problems in the integration tests to `software-factory:integration-tester`. Then repeat steps 2 to 5 for what changed. Fix minor findings only when they are cheap; otherwise add them to the slice's notes.
7. **Commit.** Once the build and all tests pass and no blocking finding is open, commit the slice locally on the working branch.
8. **Record.** Update `progress.md` next to the spec: slice status, ACs covered, test totals, deferred findings, decisions made. Another session should be able to continue from this file alone.

## Stop and ask the user when

- the same slice has been through three rounds of fixes and still has a failure or blocking finding
- an agent reports that the spec or design is wrong, or two agents disagree on something the spec does not settle
- the work needs something the user has not agreed to: a paid service, an account, a new major dependency, installing software, or more scope

Give the options, what each costs, and your recommendation.

## Always

- Never lower the bar to finish: no skipped tests, loosened assertions or hidden warnings.
- Never push, open a pull request, publish or deploy without a clear yes from the user for that action.
- Report failures and unverified parts as plainly as successes.
