---
name: build-app
description: Builds a new application from an idea, taking it through spec, architecture, scaffold, feature slices, testing, review and release preparation with the lifecycle agents. For one feature in an existing repository, use build-feature.
argument-hint: "[what the app should do]"
disable-model-invocation: true
---

# Build an application

Idea: $ARGUMENTS

If the idea is empty, ask what to build. Read `${CLAUDE_SKILL_DIR}/../build-feature/delivery-loop.md` before starting; it covers how to brief agents, the build and review loop, and when to stop.

## 1. Prepare

- Agree on a name and location. The default is a new folder inside the current one. If it already has a `docs/specs/app/progress.md`, continue from there.
- Create the folder and run `git init`.
- Check which SDKs, runtimes and container tools are installed. The architect needs this.

## 2. Spec

Run `software-factory:product-analyst` to write `docs/specs/app/spec.md`. Put its open questions to the user, then send the answers back to it to finish the spec.

**Gate 1.** Show the scope, what is left out, and the slices. Wait for approval. Recommend a first version of three to five slices, and move the rest to a later list.

## 3. Architecture

Run `software-factory:architect` to write `docs/specs/app/design.md` and the first ADRs. Pass on any technology the user named. If they named none, tell the architect that the user works in .NET with Clean Architecture, and that it should propose this unless the app clearly calls for something else.

**Gate 2.** Show the stack, the structure, the data model, what must be installed, and the decisions that are the user's. Wait for approval.

## 4. Scaffold

- Have `software-factory:developer` create the solution, from a template if the design names one, with one trivial endpoint or page, a unit test project and an integration test project. Remove the template's sample features.
- Write a `CLAUDE.md` holding the build, test and run commands, the structure, and the conventions the design sets. Keep it under a page. If the template brings an `AGENTS.md`, refer to it instead of repeating it.
- Have `software-factory:release-engineer` add `.gitignore`, the CI workflow and a README.
- Run the build and tests from a clean state, then commit. No feature work starts until this passes.

## 5. Deliver

Run the delivery loop for each slice in order. After the first slice, show the user the working result and how to try it, and ask whether the direction is right before going on. After later slices, give a short status and continue.

## 6. Harden

- Run `software-factory:code-reviewer` and `software-factory:security-reviewer` over the whole application, in parallel.
- Run `software-factory:integration-tester` across all ACs, including flows that cross slices.
- Run `software-factory:release-engineer` to check that a fresh clone builds, tests and runs from the README.
- Fix blocking problems through the delivery loop.
- Start the app yourself and walk through its main flow.

## 7. Finish

Tell the user what was built, how to run it, each AC with its result, deferred findings, and anything unverified.

**Gate 3.** Ask whether to create a remote repository and push. Ask about visibility too, and suggest private. Deployment is a separate decision; list the steps and leave it to the user.
