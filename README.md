# Software factory

A Claude Code plugin that takes software from an idea to reviewed, tested commits. Agents do the work, and you approve the scope, the design and anything that leaves your machine.

## Skills

| Skill | Use it for |
|---|---|
| `/software-factory:build-app` | A new application, from idea to release preparation |
| `/software-factory:build-feature` | One feature in an existing repository |

Both follow the same [delivery loop](plugins/software-factory/skills/build-feature/delivery-loop.md): build, check, integration tests, review, fix, commit. The loop stops and asks after three rounds of fixes.

## Agents

`product-analyst`, `architect`, `developer`, `integration-tester`, `code-reviewer`, `security-reviewer` and `release-engineer`. As part of the plugin, their names start with `software-factory:`.

## Install

In Claude Code:

```
/plugin marketplace add Facusa7/software-factory
/plugin install software-factory@software-factory
```

To try a local copy without installing it:

```
claude --plugin-dir ./plugins/software-factory
```

## Run it from GitHub

An issue becomes a plan, and an approved plan becomes a pull request:

```mermaid
flowchart TB
    subgraph plan["1. Plan"]
        direction LR
        issue["You write<br/>an issue"] --> spec["Agents write<br/>a plan"] --> compare["Separate agent<br/>compares it<br/>with the issue"] --> approve{"You<br/>decide"}
        approve -- "/revise" --> spec
    end
    subgraph build["2. Build"]
        direction LR
        tests["Separate agent<br/>turns criteria<br/>into tests"] --> code["Agents write,<br/>test and review<br/>the code"]
    end
    subgraph prove["3. Prove"]
        direction LR
        run["Tests run on<br/>old and new code"] --> proven{"Proven?"}
        pr["Pull request,<br/>CI runs all tests"] --> merge["You review<br/>and merge"]
        proven -- "yes" --> final["Separate agent<br/>compares the code<br/>with the issue"] --> pr
        proven -- "no" --> stop["No pull request,<br/>you get the reason"]
    end
    plan -- "/approve" --> build --> prove
    prove -- "/fix on the pull request" --> build

    classDef person fill:#fde68a,stroke:#b45309,color:#1f2937
    classDef agent fill:#ddd6fe,stroke:#6d28d9,color:#1f2937
    classDef script fill:#bbf7d0,stroke:#15803d,color:#1f2937
    class issue,approve,merge person
    class spec,compare,tests,code,final agent
    class run,proven,pr,stop script
```

🟨 You · 🟪 Claude agents · 🟩 Automated scripts, no AI

1. Add the label `factory` to an issue, or comment `/plan`. The factory replies with a short plan, what you have to decide, and an independent check of it against your issue, and commits the full spec and design to the branch `factory/issue-<number>`.
2. Comment `/revise` with what to change, or `/approve` to build it.
3. The factory turns the acceptance criteria into checks, then builds, tests and reviews the change. If the checks prove it, it opens a pull request, and starts the repository's CI on it. You merge it.
4. To have something changed first, comment `/fix` on the pull request, followed by what to change. The factory changes the code, proves it again and answers there. If the fix cannot finish or is not proven, the pull request stays as it was. A fix keeps to the approved plan; to change that, comment `/revise` on the issue.

If a build cannot finish or is not proven, it says why and keeps its work on the branch. `/approve` continues from there.

Work on an issue always continues from its branch. To start over from the current default branch, for example after merging, delete `factory/issue-<number>` first.

### Which skills run, and when

A script starts a new Claude session for each skill, always in this order, so the agents doing the work cannot skip a check.

| You do | Skills the script calls, in order |
|---|---|
| Add the label `factory`, or comment `/plan` or `/revise` | `plan-issue`, then `check-plan` |
| Comment `/approve` | `write-checks`, `review-checks`, `build-plan`, then `check-build` |
| Comment `/fix` on the pull request | `fix-build`, then `check-build` |

`write-checks` and `review-checks` repeat up to three times if the review finds problems. They are skipped when the plan already has good tests, and run during a `/fix` only if the tests have to change. `check-build` runs only for a result that is proven, or in a project that cannot run checks.

### How a result is proven

- **The plan against your issue.** An agent that did not write the plan compares the two, and lists what is missing, added or untrue. You decide, because only you know what you meant.
- **The code against the plan.** Before any code exists, another agent turns each acceptance criterion into a test of the running application. A third agent works out every expected result again, and a script tries the tests on the old code; a build only starts when every criterion has a good one. The agents that write the code cannot change those tests. A separate job runs them on the old and the new code. New behaviour has to fail before and pass after, and behaviour that should stay has to pass both times.
- **Everything else that is tested.** The same job runs all the project's tests on the new code, if the project has a script for it, and looks whether an existing test was changed. If they fail, there is no pull request.
- **The code against your issue.** When the result is proven, an agent that saw none of the work reads your issue, the change and the tests. It says what is missing, what was left behind, and where a test shows less than it seems to. This is an opinion and not proof, so it does not stop the pull request.
- **The rest is yours.** Criteria that a test cannot judge are listed for you to check by hand, with screenshots where the project can take them.

A criterion that was only checked by searching the files for words, for example that a library is no longer used, is counted apart from those tested by running the application.

The pull request starts with what changed, whether it is proven, how it compares with your issue, and what to check before merging, such as a review that was skipped. The result for each criterion and the rest of the evidence are folded below it. A script decides this layout, not the agents. A build that is not proven does not get a pull request, and says which criteria failed. If the plan misunderstood you, the tests prove the wrong thing, so read the plan before you approve it.

### Set up a repository

1. In the repository that will use the factory, under Settings > Actions > General > Workflow permissions, turn on "Allow GitHub Actions to create and approve pull requests". Without it, the factory gives you a link to open the pull request yourself.
2. Add one Actions secret there: `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`, uses your subscription) or `ANTHROPIC_API_KEY`. If both exist, the API key is used.
3. Create the label `factory`.
4. Add these files to its default branch:
   - `.github/workflows/factory.yml`, which calls [the workflow here](.github/workflows/factory.yml). See the example below.
   - `.github/actions/factory-setup/action.yml`, which installs what the build and tests need.
   - `.github/factory/run-checks.sh` and a `README.md` next to it, which run the checks for one issue and explain how to write them. Without the script, results are marked as not proven. A branch from before you added it has to be updated first.
   - `.github/factory/run-all.sh`, which runs everything your CI tests and fails if anything does. Optional; without it, only the checks for the issue are run before the pull request opens.
   - A CI workflow with a `workflow_dispatch` trigger, named `ci.yml` or passed as `ci-workflow`.

`.github/workflows/factory.yml`:

```yaml
# Label an issue "factory" to get a plan as a comment, then answer with /approve or /revise.
# Comment /fix on its pull request to have something changed.
name: Factory

on:
  issues:
    types: [labeled]
  issue_comment:
    types: [created]

permissions: {}

jobs:
  factory:
    if: >-
      github.event.issue.state == 'open' && (github.event.issue.pull_request &&
        startsWith(github.event.comment.body, '/fix') ||
        !github.event.issue.pull_request && (
          github.event.label.name == 'factory' ||
          startsWith(github.event.comment.body, '/plan') ||
          startsWith(github.event.comment.body, '/revise') ||
          startsWith(github.event.comment.body, '/approve')
        ))
    # One run at a time for each issue. Here and not at the top, so that ordinary comments, which
    # are skipped by the condition above, cannot replace a command that is waiting.
    concurrency:
      group: factory-${{ github.event.issue.number }}
      cancel-in-progress: false
      # Without this, a new command replaces one that is already waiting.
      queue: max
    permissions:
      actions: write
      contents: write
      issues: write
      pull-requests: write
    uses: Facusa7/software-factory/.github/workflows/factory.yml@main
    secrets:
      claude-code-oauth-token: ${{ secrets.CLAUDE_CODE_OAUTH_TOKEN }}
      anthropic-api-key: ${{ secrets.ANTHROPIC_API_KEY }}
```

This runs whatever is on `main` here, with your secret and write access to your repository. To decide for yourself when it changes, use a fork, and replace `Facusa7/software-factory` with its name in your workflow and in the fork's own `factory.yml`.

The time limits, model, Claude Code version and spending limits are inputs of the workflow. A plan or a fix stops at an estimated $3 and a build at $5, counting all its Claude sessions together (`plan-budget-usd`, `fix-budget-usd`, `build-budget-usd`). It can go slightly over, because the reply that reaches the limit still finishes. With a subscription the amount is an estimate of use, not a bill.

### What protects the repository

- Only people with write access can start a run, and only their comments reach the planning agents. The text of the issue itself always does, so read an issue someone else wrote before you label it. Builds see only the approved plan, and a fix sees its pull request and that plan.
- The agents run in a job that cannot write to GitHub. Another job, which runs no agent and none of their code, checks the commits and pushes them.
- A plan can only change `docs`. A build or a fix cannot change the approved plan, the checks for it, `.github`, `.claude` or `.mcp.json`.
- An approval only counts for the spec and design that the last plan comment linked to.
- The factory never merges.

**What it does not protect:** commands that run during a plan or build, including code from packages, could find the Claude credential if they looked for it. So can anyone with write access, by adding a workflow of their own. Claude Code can isolate commands completely, but that blocks Docker, which integration tests need. Use a credential you can revoke, and for an API key, set a spending limit.

In a public repository, other people can also read the run logs and download what the agents did, including full transcripts.

### Tests

`tests/run.sh` checks the scripts with stand-ins for GitHub and Claude. It needs Linux, git, jq and Node.js.

## Not built yet

- Starting a fix by itself, when CI fails or the final check finds something.
- Issue triage, automatic reviews of other pull requests, and a weekly summary.
