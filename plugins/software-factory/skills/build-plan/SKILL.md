---
name: build-plan
description: Unattended build run for an approved plan. Builds, tests and reviews it with the developer, integration-tester, code-reviewer and security-reviewer agents, and leaves local commits. Used by the factory workflow.
argument-hint: "[spec folder] [output folder]"
disable-model-invocation: true
---

# Build an approved plan

Arguments, in order: the spec folder and the output folder: $ARGUMENTS

A person approved the `spec.md` and `design.md` in the spec folder. Build those, and do not edit either file. If they are wrong, report `blocked` and say what should change.

Nobody can answer you during this run. Read [delivery-loop.md](../build-feature/delivery-loop.md) and follow it, with this change: wherever it says to stop and ask the user, stop the work and report `blocked` instead.

## Work

1. Read the project's guidance, the spec and the design. If the spec folder has a `progress.md`, continue from it.
2. Find the build and test commands and run them. If they already fail before you change anything, report `blocked` with the output.
3. Run the delivery loop for each slice in the plan, on the current branch.
4. Run the full build and every test suite once more on the final commit. If there was more than one slice, run `software-factory:code-reviewer` over the whole branch diff.
5. Commit everything that belongs to the work, including `progress.md`. Do not push, switch branches or rewrite earlier commits.

Do not change `.github`, `.claude` or `.mcp.json` in any commit; a result that does is thrown away. If the work needs it, finish what you can and list it as a step for the person.

## Report

Write these files in the output folder:

- `title`: one line for the pull request, in the style of the repository's commit messages.
- `comment.md`: the pull request description, in plain language. Cover what changed, each AC with its result and the test that covers it, the exact test commands with their totals, what the reviewers found and what was done about it, and anything unverified or left out.
- `status`: one word. Write `ready` only if the full build and all tests pass on the final commit, every AC in the plan is met, and no blocking finding is open. Otherwise write `blocked`, and say in `comment.md` what is missing and what you need from the person.
