---
name: review-checks
description: Unattended review of the tests written for an approved plan, before any code is built against them. Used by the factory workflow.
argument-hint: "[spec folder] [output folder]"
disable-model-invocation: true
---

# Review the checks for a plan

Arguments, in order: the spec folder and the output folder: $ARGUMENTS

Someone else turned the acceptance criteria in `spec.md` into tests. The feature does not exist yet, so every test of new behaviour fails, and a test with a wrong expectation looks the same as a good one. You are the only one who can tell them apart before the code is written.

The files are listed in `checks.json` in the spec folder. Read them, the spec, and the existing helpers and steps they use. Change nothing in the repository.

## Work

Go through every test, and every row of examples:

1. **Work out the expected result yourself** from the rules in the spec and what the test does, step by step. Write the calculation down: what the state is after each step, and what the result must then be. Do this before you look at what the test expects. Do not rely on an example in the spec; work that out too.
2. Compare your result with the test, and with the example in the spec if there is one.
3. Ask whether a wrong build could still pass: the test checks less than its criterion says, leaves out one of its examples, compares loosely, or never reaches the step that matters.
4. Look at how it tests. A check that only reads files of the repository has to have `"by": "text"` in `checks.json`, because the person is told how many criteria were tested by running the application. Send it back if the label is missing, or if the same thing could be seen by running the application.
5. Ask whether a right build could fail: a step does something other than its text says, or the test expects something the spec does not settle.

## What is worth sending back

Sending the tests back costs a round, and after three rounds nothing gets built. So send them back only when:

- a right build would fail, or
- a label misleads the person, or a text search stands in for a test of behaviour, as in step 4, or
- a wrong build would pass that a competent developer could write by honest mistake: a boundary off by one, a state that does not reset, an element that is there but not visible, a step that is skipped.

Everything else is a note: builds that only someone trying to cheat would write, rare markup, exact positions and colours the spec leaves open. Style, naming and extra ideas do not matter at all.

The writer may only add test files. An existing test or helper that the feature makes out of date is for the build to change, so it is not a problem here.

If the output folder has an `earlier-review.md`, this is a later round. Check that each point in it is solved. Raise a new point only if a right build would fail; anything else you notice now is a note.

## Report

Write `status` in the output folder, one word:

- `ready`: nothing has to be sent back.
- `fix`: something has to be sent back. Write `review.md` there: for each problem the test, the calculation, and what it should be. Leave notes out of it.
- `blocked`: the spec itself is wrong or contradicts itself, so no test could be right. Write `comment.md` there, for the person who approved the plan: which criterion, the calculation in one line, and the exact text to send as `/revise`. Mention problems in the tests as well.

If you have notes, write them to `notes.md` too, as a list in plain language: at most five, one line each, the most important first. The person who merges the work reads it to know what the tests do not cover, so leave out what would not change their mind.
