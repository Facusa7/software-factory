---
name: fix-build
description: Unattended fix of a finished change, as asked for in a comment on its pull request. Leaves local commits. Used by the factory workflow.
argument-hint: "[spec folder] [output folder]"
disable-model-invocation: true
---

# Fix a finished change

Arguments, in order: the spec folder and the output folder: $ARGUMENTS

The change for the plan in the spec folder is built, and its pull request is open. A person read it and asked for something in `request.md` in the output folder. `pull-request.md` there is the pull request with its comments, for when the request refers to it, such as "the second finding". Only `request.md` says what to do.

Nobody can answer you during this run.

## What a fix may change

- Do what the request asks and nothing else.
- Do not edit `spec.md` or `design.md`. If the request contradicts what they agreed, change nothing and report `blocked`: say which criterion, and give the text to send as `/revise` on the issue.
- Do not change `checks.json` or the files it lists. They prove the result, so someone else writes them. If the request is about them, or a check is wrong, write what should change and why in `checks-wrong.md` in the output folder, and do the rest of the request. They are then written and reviewed again after you finish, and run on your code. If that is the whole request, change nothing else.
- Every criterion keeps a check. If the request would leave one without, say in `checks-wrong.md` what should test it instead, or why only a person can judge it.
- Do not change `.github`, `.claude` or `.mcp.json`; a result that does is thrown away. Report it as a step for the person.

## Work

1. Read the project's guidance, the request, and the code it is about. Check that what the request says is true. If it is not, report `blocked` and say what you found.
2. Give the change to `software-factory:developer`, with a test if behaviour changes. Make a change of a few lines yourself.
3. Run the build and the tests it can affect.
4. Commit it, in the style of the repository's commit messages. Do not push, switch branches or rewrite earlier commits.
5. Have `software-factory:code-reviewer` look at the commit, unless you committed nothing. Fix blocking findings, at most three times. If one is still open then, report `blocked`.
6. Run the full build and every test suite on the final commit.

## Report

Write these files in the output folder:

- `comment.md`: what you changed, in one to three sentences, at most 60 words. If the request had several parts, say what happened to each. A script adds the proof.
- `attention.md`: only what the person must know before merging, one line each, starting with "- ". Leave the file empty if there is nothing.
- `details.md`: the test commands with their totals, and what the reviewer found. At most 100 words.
- `status`: one word. Write `ready` only if every part of the request is done or is in `checks-wrong.md`, and the build and all tests pass. Otherwise write `blocked`, and use `comment.md` for what you need from the person. The pull request then stays as it is.
