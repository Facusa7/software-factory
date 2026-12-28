---
name: build-feature
description: Takes one feature in an existing repository from request to reviewed, tested local commits, using the product-analyst, architect, developer, integration-tester, code-reviewer and security-reviewer agents.
argument-hint: "[what the feature should do]"
disable-model-invocation: true
---

# Build a feature

Request: $ARGUMENTS

If the request is empty, ask what to build. Read [delivery-loop.md](delivery-loop.md) before starting; it covers how to brief agents, the build and review loop, and when to stop.

## 1. Prepare

- Confirm this is a git repository with no uncommitted changes. If there are some, ask what to do with them.
- Read the project's guidance and find its build and test commands. Run them now. If they already fail, tell the user before adding anything.
- If `docs/specs` already has a folder for this feature, read its `progress.md` and continue from there.
- Create a branch, `feature/<short-name>`.

For a small change with obvious requirements, say so and offer to skip the separate spec and design.

## 2. Spec

Run `software-factory:product-analyst` to write `docs/specs/<short-name>/spec.md`. Put its open questions to the user, then send the answers back to it to finish the spec.

**Gate 1.** Show the scope, the acceptance criteria and the slices. Wait for approval.

## 3. Design

Run `software-factory:architect` to write `docs/specs/<short-name>/design.md`.

**Gate 2.** Show the approach, the contracts, any new dependency, and the decisions that are the user's. Wait for approval, then commit the spec and design.

## 4. Deliver

Run the delivery loop for each slice.

## 5. Finish

- Run the full build and test suite once more.
- If there was more than one slice, run `software-factory:code-reviewer` over the whole branch diff to catch problems between slices.
- Tell the user what was built, each AC with its result, deferred findings, and anything unverified.

**Gate 3.** Ask whether to push the branch and open a pull request. Do it only on a yes.
