# The factory

Changes reach `main` through a fixed flow. An agent implements an issue, a separate agent reviews
the pull request, and the maintainer approves and merges. This applies to every repository in the
organization whose `factory` property is `true`.

```
issue ──(maintainer adds agent:plan)──▶ plan comment ──(maintainer relabels agent:ready)──┐
issue ──(maintainer adds agent:ready)─────────────────────────────────────────────────────┴▶ implementer
                                                                                        │
                                              PR on agent/<issue>-<slug>, "Closes #n"   ▼
                         ┌──────────────────────────────────────────────────── CI + reviewer
                         │                                                        │
                 review:changes ──▶ fix job pushes ──▶ reviewed again       review:passed
                 (at most 2 rounds, then human:review)                            │
                                                                                  ▼
                                                     human:review: maintainer approves and merges
                                                     or comments + agent:fix ──▶ fixer pushes ──▶ reviewed again
```

## Labels

| Label | Set by | Meaning |
|---|---|---|
| `agent:plan` | Maintainer, on an issue | The agent posts an implementation plan and changes nothing |
| `agent:ready` | Maintainer, on an issue | The agent implements the issue and opens a pull request |
| `agent:fix` | Maintainer, on an `agent/*` PR | The agent addresses your comments posted since the last commit |
| `agent:working` | Workflow | An agent run is in progress on this issue or PR |
| `review:changes` | Workflow | The reviewer found blocking issues |
| `review:passed` | Workflow | The reviewer found no blocking issues |
| `human:review` | Workflow | Waiting for the maintainer |
| `feature`, `bug`, `chore` | Issue templates | Kind of change |
| `standards` | Anyone | The issue changes the coding standards |

Only a label that the **maintainer** adds starts an agent: the account named in the
`FACTORY_MAINTAINER` Actions variable, set on the organization so every repository shares it. If the
variable is missing, nothing starts. Anyone else's label, and any issue text or comment, starts
nothing. The maintainer is also the account whose comments `agent:fix` reads, and the reviewer the
PR is assigned to.

## Workflows

Each repository has one short caller, `.github/workflows/factory.yml` (from [templates/](../templates)),
which calls the reusable workflows in this repository:

| Workflow | Trigger in the caller | What it does |
|---|---|---|
| [agent-implement.yml](../.github/workflows/agent-implement.yml) | `agent:plan` or `agent:ready` added to an issue | Plans or implements the issue |
| [agent-fix.yml](../.github/workflows/agent-fix.yml) | `agent:fix` added to an `agent/*` PR | Collects your comments since the last commit, plus the reviewer's findings, and fixes what you asked |
| [agent-review.yml](../.github/workflows/agent-review.yml) | A non-draft PR from a branch in the repository is opened or updated | Reviews against the repository's review checklist. If it requests changes on an `agent/*` branch, the fix job addresses them |

Each repository also has its own CI, whose job must be named `Build and test`: the organization
ruleset requires that check.

What differs between repositories is passed in by the caller:

- `maintainer`: `vars.FACTORY_MAINTAINER`, set once on the organization
- `verify`: the format, build and test commands the agents run before they commit
- `allowed-tools`: the Claude Code tools those commands need, such as `Bash(dotnet build:*)`
- `checklist` (review only): the review checklist, by default `docs/standards/review-checklist.md`

The stack's setup (SDKs, tools) is a composite action in the repository,
`.github/actions/factory-setup/action.yml`. The workflows run it after checkout when it exists.

All three agents use the
[Claude Code GitHub Action](https://github.com/anthropics/claude-code-action), pinned to a commit.
Each agent has an explicit allow-list of tools:

- **Implementer and fixer:** read and edit files; the repository's `allowed-tools`; git status,
  diff, log, add, commit and push; plus the `gh` commands they need. They can't merge or approve,
  and they can't edit anything under `.github/`.
- **Reviewer:** read files, read the PR and issue, and post comments. It can't change code or run
  the build.

Claude's `git push` can update only its own branch, and the ruleset blocks direct pushes to `main`.

### Versions

Callers use `@v1`. A change to these workflows reaches the repositories only when the `v1` tag
moves, so test it first from one repository by pointing its caller at a branch or commit SHA. A
breaking change to the inputs gets `v2`.

### Writing a good issue

The agent can do only what the issue makes clear. Use the templates, and:

- Keep it to one pull request's worth of work. Split anything bigger into several issues.
- Write acceptance criteria as checkable statements. Each one becomes a test.
- Say what's out of scope.
- Use `agent:plan` for anything that isn't obvious, read the plan, and answer its questions in a
  comment before relabelling `agent:ready`.

### Asking for changes on an agent PR

1. Leave your feedback on the PR: inline comments, a review, or a PR comment. A short comment like
   "fix" on one of the reviewer's inline findings means "apply that finding".
2. Add `agent:fix`. The fixer reads every comment of yours since the PR's latest commit, makes those
   changes, pushes, and posts what it did. The push starts CI and a new review.

If there are no new comments from you, it asks for them and stops.

The push starts a new review like any other. The two-round limit counts the reviewer's
"Changes requested" verdicts on the PR, including ones that follow an `agent:fix` push. Both fixers
share one queue per PR, so they never push to the same branch at the same time. If one is already
queued, the newer request replaces it.

`@claude` mentions are handled by the Claude GitHub App itself, in a cloud session outside GitHub
Actions. They work, but without the factory's tool limits and prompts. Use `agent:fix` instead.

### When it goes wrong

- **A fixer finished without pushing or commenting:** the run fails with "The fixer pushed no commit
  and posted no comment", and the PR gets a link to the run. Read the agent's log in that run.
- **A label on an older PR starts nothing:** PR workflows run from the PR's test-merge commit, which
  GitHub only rebuilds when something happens on the PR. After the caller changes on `main`, close
  and reopen the PR (this doesn't touch its branch), then add the label again.
- **Nothing starts at all:** check that `FACTORY_MAINTAINER` names your account and is visible to
  the repository, and that the label was added by that account.

- **The agent asks a question instead of opening a PR:** answer in a comment and add `agent:ready`
  again.
- **The run fails:** the workflow comments on the issue with a link to the run. Fix the cause, then
  add the label again.
- **Two fix rounds didn't settle the review:** the PR gets `human:review` with the open findings.
  Push a fix yourself, or say what to do in a comment and add `agent:fix`.
- **The verdict is missing:** the PR gets `human:review` and a link to the run.

## Organization setup (done once)

| Setting | Where |
|---|---|
| `FACTORY_MAINTAINER` variable, all repositories | Organization → Actions variables |
| `CLAUDE_CODE_OAUTH_TOKEN` secret, all repositories | Organization → Actions secrets. Create it with `claude setup-token`, then `gh secret set CLAUDE_CODE_OAUTH_TOKEN --org swilleylabs --visibility all`, which prompts for the value |
| Read-only workflow token; workflows can't approve PRs | Organization → Actions → General |
| Approval before outside contributors' workflows run | Organization → Actions → General |
| `factory` custom property (true/false) | Organization → Custom properties |
| `factory: main` ruleset: PR required, one code-owner approval, `Build and test` must pass, squash only, no force pushes or deletion; organization admins can bypass it to merge their own PRs | Organization → Rulesets, applied to repositories whose `factory` property is `true` |
| Claude GitHub App, all repositories | Organization → GitHub Apps. The agents' pushes and PRs go through it, which is why they trigger CI |
| Default issue templates and PR template | This repository's `.github/`. A repository with its own templates uses those instead |

Agent runs use your Claude plan's usage limits.

## Putting a repository on the factory

1. Run `scripts/setup-repo.sh swilleylabs/<repo>` from this repository. It sets the labels, the
   squash-only merge settings and the `factory` property, which turns on the organization ruleset.
2. Copy [templates/.github](../templates/.github) into the repository. Fill in `verify` and
   `allowed-tools` in `factory.yml`, and the setup steps in `actions/factory-setup/action.yml`.
3. Add `CODEOWNERS` (`* @<maintainer>`), an `AGENTS.md` that gives the build commands and points to
   the repository's standards, and a review checklist at the `checklist` path.
4. Make sure the CI job is named `Build and test`. Until it reports, the ruleset blocks merges.
