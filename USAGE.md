# Usage guide

What to run for each job a software engineer does. The commands come from this bundle, from the
plugins `claude-settings/settings.json` enables, and from Claude Code itself. Built-in commands vary
by Claude Code version. Installing is in the [README](README.md).

- [Starting work](#starting-work)
- [Understanding code](#understanding-code)
- [Designing and planning](#designing-and-planning)
- [Building](#building)
- [Debugging and performance](#debugging-and-performance)
- [Testing](#testing)
- [Reviewing my own work](#reviewing-my-own-work)
- [Reviewing others' PRs](#reviewing-others-prs)
- [Shipping](#shipping)
- [Security](#security)
- [Maintaining a codebase](#maintaining-a-codebase)
- [Documents and diagrams](#documents-and-diagrams)
- [Long or large work](#long-or-large-work)
- [Looking after the setup](#looking-after-the-setup)

The global rules load by themselves, and so do the `ponytail`, `caveman` and `security-guidance`
plugins. You type nothing for those, and none of them replaces a review. A row that says a command commits, pushes or posts does so as
part of its job.

## Starting work

| Task | Run |
|---|---|
| Pick up a GitHub issue, or check that it is ready | `/issues` ("work on #n", "is this ready"). Comments on the issue if it is not ready, and assigns it to you when you start |
| File an issue | `/issues`. Also comments on overlapping issues |
| Triage incoming issues and outside PRs | `/mattpocock-skills:triage`. Posts comments, changes labels and closes issues. **On a PR it checks out and runs the code: trusted authors only** |
| First session in a repo with no `CLAUDE.md` | `/init` |
| Get back the context of earlier work | `/pstack:recall` |

## Understanding code

| Task | Run |
|---|---|
| Learn how something works | `/pstack:how` |
| Learn why it was built that way | `/pstack:why` |
| Find your way around an unfamiliar repo | `/caveman:caveman-explore` |
| Have a body of work explained until you follow it | `/pstack:teach` |
| Research a question against primary sources | `/mattpocock-skills:research` |

## Designing and planning

| Task | Run |
|---|---|
| Stress-test a plan or idea | `/mattpocock-skills:grill-me`, or `/mattpocock-skills:grill-with-docs` to record decisions |
| Shape a module's interface | `/mattpocock-skills:codebase-design` |
| Sketch types and structure before code | `/pstack:architect` |
| Name the concepts of a domain, record a decision | `/mattpocock-skills:domain-modeling` |
| Answer a design question with a throwaway build | `/mattpocock-skills:prototype`. Commits it to a throwaway branch and notes it on the issue |
| Write a spec, then split it into issues | `/mattpocock-skills:to-spec`, then `/mattpocock-skills:to-tickets`. Both publish to the issue tracker |
| Write and review a design document | `/egm:egm` |

Run `/mattpocock-skills:setup-matt-pocock-skills` once per repo before `triage`, `to-spec`,
`to-tickets`, `wayfinder` or `/mattpocock-skills:code-review`. Setup edits `CLAUDE.md` or `AGENTS.md`, adds
files under `docs/agents/` and creates missing labels.

## Building

| Task | Run |
|---|---|
| Build from a spec or issues | `/mattpocock-skills:implement`. Commits to the current branch |
| Build a feature that could easily grow too big | `/caveman:lean-build` |
| Make a small, targeted change | `/caveman:surgical-patch` |
| Restructure without changing behaviour | `/caveman:safe-refactor` |
| Change a schema, API or protocol with a way back | `/caveman:migration` |
| Design or reshape a user interface | `/frontend-design:frontend-design` |
| See the change working in the app | `/run` |

## Debugging and performance

| Task | Run |
|---|---|
| Bug with a known cause | `/caveman:surgical-patch` |
| Unknown cause or intermittent failure | `/caveman:investigate-first` |
| Hard bug or performance regression | `/mattpocock-skills:diagnosing-bugs` |
| Check a performance number before reporting it | `/pstack:benchmark-checklist` |

## Testing

| Task | Run |
|---|---|
| Build or fix test-first | `/mattpocock-skills:tdd` |
| Give a project a way to drive its app and check it | `/pstack:create-verification-skill` |
| Prove finished work meets its acceptance criteria | `/caveman:verify-and-stop` |

## Reviewing my own work

Two rules apply to every review here and below:

- **Review in a fresh context.** `/clear` or start a new session first. The session that wrote the
  code is the worst judge of it.
- **A finding is a claim.** Check it against the code before acting on it or posting it.

1. **Clean up (optional):** `/simplify`. It edits code, so it goes before the review.
2. **Review:** in a fresh context, `/code-review high`.
3. **Security:** `/security-review` when the change meets the security review trigger in
   `global-rules.md` §Secrets and data.
4. **Fix, then re-run** the step that found the problem.
5. **Open the PR.** It carries the review record: `global-rules.md` §Version control.

Add these when the change calls for it:

| When | Run |
|---|---|
| Large or risky change | `/code-review ultra` (cloud, billed) |
| Want every finding proven by running it | `/pstack:interrogate` |
| Want to know what else it could break | `/pstack:blast-radius` |
| Built from an issue or spec | `/mattpocock-skills:code-review origin/main`: checks against the spec and the repo's standards. Sees committed work only. Needs the setup under [Designing and planning](#designing-and-planning) |
| New tests, error handling or types | `/pr-review-toolkit:review-pr tests errors types`. Run it before committing, because it reads `git diff`. Name the aspects: the default also runs a simplifier that edits code |
| A second opinion, including what to delete | `/ponytail:ponytail-review` |
| The thing to review is a design document | `/egm:egm-review` |

## Reviewing others' PRs

**Do not run code from a fork or an author you don't trust.** Tests, build scripts and
`/pstack:interrogate` all execute it on your machine. Do not start a session inside a checkout of
it either, because the branch's own `CLAUDE.md` and project settings would apply to that session.
Review it from your default branch with `gh`.

1. **In a fresh session**, from a clean clone on the default branch: `/review-pr <n>`.
2. **Pick the findings** to post. The skill saves them as a pending review.
3. **Submit** that review on the PR page. Nobody else sees it until you do.

| Plugin | When | How |
|---|---|---|
| `pr-review-toolkit` | The diff changes error handling, risky logic or types | Nothing to do: `/review-pr` runs its specialists. Never `code-simplifier`, which edits code |
| `claude-security` | Security-sensitive diff (same trigger as above), **trusted authors only** | It scans the checked-out branch. Run `gh pr checkout <n>`, start a new session, then `/claude-security:claude-security scan my branch --base origin/<base branch>` |
| `pstack` | The code is unfamiliar | `/pstack:how` explains it |
| `pstack` | You want findings proven by a run, **trusted authors only** | Run `gh pr checkout <n>`, start a new session, then `/pstack:interrogate`. It runs the PR's code |
| `egm` | The PR is a design document | Save it with `git show '<sha>:<path>'` to a file outside the repo, then give `/egm:egm-review` that path |

The `mattpocock-skills`, `ponytail` and `caveman` reviews are left out here, because they mostly
repeat what `/review-pr` and `/code-review` do.

`/pr-review-toolkit:review-pr` is a different skill from `/review-pr`: it reviews your local diff.

## Shipping

| Task | Run |
|---|---|
| Write a commit message | `/caveman:caveman-commit` |
| Write a PR body | `/mattpocock-skills:pr` |
| Get an open PR through CI, conflicts and review comments | `/steward`. Pushes, and can watch for up to 7 days |
| Take a task all the way to a reviewed PR | `/ponytail:ponytail-task-to-pr`. After your go-ahead it commits, pushes, opens the PR, posts reviews, replies to commenters and resolves threads |

## Security

| Task | Run |
|---|---|
| Review the pending change | `/security-review` |
| Scan a repository or a branch | `/claude-security:claude-security`. **Trusted code only**; a branch scan covers committed changes |
| Model a repository's threats | `/claude-security:threat-model` |
| Audit what is reachable before login | `/claude-security:attack-surface-analysis` |

## Maintaining a codebase

| Task | Run |
|---|---|
| Audit a whole repo | `/ponytail:ponytail-audit` |
| List deferred shortcuts | `/ponytail:ponytail-debt` |
| Sort and remove code comments | `/delete-comments`. Commits, files issues, pushes and opens a draft PR |
| Find places to deepen the architecture | `/mattpocock-skills:improve-codebase-architecture` |
| Find and prevent mistakes agents repeat | `/pstack:correct`. Commits each fix |
| Document a directory tree | `/egm:egm-bootstrap` |
| Check design documents against the code | `/egm:egm-drift-report` |

## Documents and diagrams

| Task | Run |
|---|---|
| Draw a diagram | `/diagram-design:diagram-design` |
| Write technical documentation | `/pstack:technical-writing` |
| Remove AI patterns from prose | `/pstack:unslop` |
| Script manual setup steps for a person | `/mattpocock-skills:wizard` |

## Long or large work

| Task | Run |
|---|---|
| Work one task end to end in a disciplined style | `/pstack:poteto-mode`. Commits, opens PRs and can post to chat or tickets without asking; its shipping steps merge PRs |
| Plan work that spans several sessions | `/mattpocock-skills:wayfinder`. Creates, assigns, comments on and closes issues, and pushes research branches |
| Split a job across parallel agents | `/pstack:swarm` |
| Compare several attempts and merge the best | `/pstack:arena` |
| Hand work to another session | `/mattpocock-skills:handoff` |
| Catch up on a long session | `/pstack:ketchup` |

## Looking after the setup

| Task | Run |
|---|---|
| Compare this machine with the repo | "does my setup differ from the repo", in this checkout |
| See what loaded, and check the install | `/context`, `/doctor` |
| Audit or update `CLAUDE.md` | `/claude-md-management:claude-md-improver`, `/claude-md-management:revise-claude-md` |
| Write or tune a skill | `/skill-creator:skill-creator` |
| Get automation suggestions for a repo | `/claude-code-setup:claude-automation-recommender` |
| Choose the models pstack uses | `/pstack:setup-pstack` |
| Turn terse replies off or on | "stop caveman", `/caveman:caveman` |
