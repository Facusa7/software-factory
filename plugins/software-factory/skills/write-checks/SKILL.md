---
name: write-checks
description: Unattended step that turns the acceptance criteria of an approved plan into tests of the running application, before the code exists. Used by the factory workflow.
argument-hint: "[spec folder] [issue number] [output folder]"
disable-model-invocation: true
---

# Write the checks for a plan

Arguments, in order: the spec folder, the issue number, and the output folder: $ARGUMENTS

A person approved the `spec.md` and `design.md` in the spec folder. Someone else will write the code. You write the tests that decide whether it does what was approved, and they are not allowed to change yours.

The tests run twice: on the code as it is now, and on the finished code. That is the proof the person sees.

## Work

1. Read the project's guidance, the spec, the contracts in the design, and `.github/factory/README.md`, which says where checks go, how they are marked and how to run them.
2. Give every acceptance criterion one of these kinds:
   - `new`: the behaviour does not exist yet. Its check has to fail now, and pass when the work is done.
   - `unchanged`: it already works and has to stay that way. Its check has to pass now and later.
   - `suite`: the criterion is that the existing tests still pass. Write no check for it. If the project has a `.github/factory/run-all.sh`, a script runs all its tests and looks whether an existing one was changed. Without that file, use `manual`.
   - `manual`: a test cannot judge it, such as whether something looks right. Use this only when there is no observable result to test, or when a test could only look for wording in a document. If the project can take a screenshot, write a check that takes one.
3. Write at least one check for each criterion that is `new` or `unchanged`. Put the criterion's number in the name of the check, for example "AC-3 an empty list has no count". Give each criterion checks of its own: a range such as "AC-4 to AC-7" does not count. When a criterion gives several examples, test every one of them.
4. Run them with the project's script. Every `new` check has to fail because the behaviour is missing, not because of a mistake in the check, such as a wrong selector or a step that does not exist. Read each failure and make sure. Every `unchanged` check has to pass. If the branch already has code from an earlier build of this issue, `new` checks may pass here; a script tries them on the code from before it.
5. Work out every expected number and text again from the rules in the spec, step by step, including the examples the spec gives. At this point a check with a wrong expectation fails just like a good one. Someone else reviews them next.

If `review.md` in the output folder has text, it says what was wrong with the checks that are there now. Solve every point in it, and work the numbers out yourself instead of copying them.

## Rules

- Go in the way a user or client does: through the page or an address of the running application. Never call the new code directly; it does not exist yet, and the checks have to build without it.
- Take the expected results from the spec, word for word where it gives text. If the spec does not settle something, do not test it.
- Test what the application does, not what its files say. Search files only for a rule about the code that should hold for good, such as "this project does not use that library", and never for the wording of a document, the name of a file, or whether a test exists: that breaks when someone rewords it, and proves nothing before. Give such a criterion `"by": "text"` in `checks.json`, so that the person sees it counted apart.
- Use exact comparisons. "Contains 3" also passes for 13.
- Add new files only, in the test folders. Reuse the existing helpers without changing them. If the spec folder already has a `checks.json`, you may also change the files it lists.
- Do not write any of the feature. Do not commit.

## Report

- Write `checks.json` in the spec folder: `{"criteria": {"AC-1": {"kind": "new"}, "AC-3": {"kind": "new", "by": "text"}, "AC-2": {"kind": "manual", "how": "Open the page and look at ..."}}}`. List every criterion. A `manual` one needs `how`: what the person should do and expect.
- Write `status` in the output folder: `ready`, or `blocked` if the criteria contradict each other or the design, or cannot be checked, or if an example in the spec does not follow from its own rules. When blocked, write `comment.md` there too, saying what you need to know.
