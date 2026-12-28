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

This repository is private, so git must already be signed in to GitHub with access to it. In Claude Code:

```
/plugin marketplace add Facusa7/software-factory
/plugin install software-factory@software-factory
```

To try a local copy without installing it:

```
claude --plugin-dir ./plugins/software-factory
```

## Not built yet

- Running from GitHub. The skills wait for approval at three gates, which an unattended run cannot do. The work needs splitting into a planning run and a building run.
- A proof script that checks new tests fail on the old code and pass on the new code.
