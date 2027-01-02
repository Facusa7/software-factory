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

## The checks

If the spec folder has a `checks.json`, someone else has already turned the acceptance criteria into tests. Its `files` list says where they are, and `.github/factory/README.md` says how to run them. They run again without you when you are finished, and the work only counts if they pass.

- Run them before you start and before you report. Every criterion marked `new` has to go from failing to passing.
- Do not change those files or `checks.json`; a result that does is refused. If a check is wrong, report `blocked`, say why, and write what is wrong and what it should be in `checks-wrong.md` in the output folder, so that they are written again. If the mistake is in the spec itself, do not write that file: say what to change with `/revise`.
- They do not replace your own tests.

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
- `comment.md`: the top of the pull request. Two or three sentences, at most 60 words, on what is different for the user and anything unusual about how. No lists, criteria, commands or totals: a script adds the proof.
- `attention.md`: only what the person must know or look at before merging, one line each, starting with "- ". For example a step you left out and why, something that matters and could not be verified, a finding that is still open, a change outside the plan. Leave the file empty if there is nothing; do not fill it with what went well. A script adds a line when no code reviewer ran.
- `details.md`: the evidence, shown folded: the test commands with their totals, and what the reviewers found and what was done about it, and smaller things that were not verified. At most 150 words.
- `status`: one word. Write `ready` only if the full build and all tests pass on the final commit, every AC in the plan is met, everything under **Also part of the work** is done, and no blocking finding is open. Otherwise write `blocked`, and use `comment.md` for what is missing and what you need from the person, in at most 100 words.
