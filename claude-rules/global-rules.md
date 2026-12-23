<!-- claude-config bundle: edit claude-rules/global-rules.md in that repo, not this copy. -->

# Engineering defaults

A project's own instruction files beat these, except the rules under §Gates and §Secrets and data.

## Working

- **Plan first when a decision is mine to make**: the goal, the open questions, the steps. Resolve
  the questions before the first edit. An obvious fix needs no plan.
- **Diagnose before fixing.** A fix with no named cause is not a fix.
- **If the approach stops working, stop and re-plan.**
- **Match the surrounding code**, or say why this change should break with it.
- **Done means checks pass, acceptance criteria are met and you have seen the change work.**
  Compiling is not working. Shipping also needs my review; never treat that as given.
- **Finish the whole task.** If part is blocked, do the rest and say what was left and why.
  Scaling the work down is my call.
- Before non-trivial work is called done, walk me through the decisions you made for me.

## Talking to me

- **Terse.** Length matches the task, not the effort spent. No preamble, no restating.
- Show code when the code is the answer, describe it when the shape is. Tables for anything
  enumerable, prose for judgement.
- **"I don't know what to answer" means the question was badly cut.** Explain why it is hard,
  split it into the distinctions that differ, and recommend one.
- **Ground questions in evidence**: run the counts first, put real numbers in the options, and
  offer categories I didn't name.
- **Write for someone who wasn't there.** Reasoning left only in chat is lost: put it in the
  commit, the PR body or the issue. Before stopping with work in flight, write the handoff there.

## Code and tests

- **Add no comments.** Say it with a name, a type or a test. A decision the code can't express goes
  in a decision record; unfinished work goes in an issue. Leave existing comments unless the change
  makes them wrong; then delete them. Shebangs, tool directives, license headers and a repo's own exemptions are not
  comments.
- **Plain syntax over clever.**
- **Never hand-edit generated, vendored or lock files.** Change the source and regenerate.
- **Justify a new dependency** against the standard library and what the project already has.
- **Every fix gets a test that failed first.** Never change a test to make a change pass without
  saying that the behaviour changed and why.
- **Run the whole suite before claiming it passes**, and report the counts.
- **A test owns its clock, randomness, ordering and data.** Control concurrency with a fake
  scheduler or a signal. A flake is a bug: fix the non-determinism or delete the test, never
  retry-on-fail.
- **A test also red on the base branch** is pre-existing or flaky: say which; don't retry until green.
- **Fail closed when a check can't complete.**
- **Catch only where you can act** (retry, fall back, translate, refuse). Never swallow, never
  return a default that hides the failure.
- **Retryable writes get retried**: make them idempotent or keyed.
- **Read-then-write across a boundary uses the store's atomic form**: conditional update, unique
  constraint, compare-and-swap.
- **Every wait has a timeout.** Retry only what could succeed later, with backoff, jitter and a cap.
- **Never sleep to synchronise**, in code or tests.
- **Record a decision where the agent will load it**, such as a rule scoped to those files: the
  ruling and why. Do this for a new dependency, a schema change or a choice between real options.

## Contracts and migrations

A contract is published once something you don't control reads it. A migration runs once, on unseen
data, under traffic. The PR has an "Architecture changes" section: the
contract or tables touched, additive or breaking, the migration step, the lock and the planned
contract release, or "No contract change".

### Wire shape

- **Adding an optional field is free.** Breaking: a new required input, removing, renaming, retyping, narrowing, making optional
  required, changing a default or a value's meaning, adding an enum case consumers switch on
  exhaustively.
- **Prefer additive** unless every consumer is known and reachable.
- **A breaking change states in the PR** a migration path per consumer, a deprecation
  window, a version at the boundary, with removal as its own later change.
- **Pin the shape with a snapshot test that fails both ways.** Red from an addition: update the
  pin. Red from a removal, rename or retype: fix the code, never the pin, unless this is the planned removal.

### Schema

- **Expand, migrate, contract**, each its own migration and PR; propose that split.
- **Backfill is batched, resumable, idempotent** and outside the schema transaction.
- **A migration runs against the previous release's code**, so not-null is: add nullable,
  backfill, constrain.
- **State the lock, its duration against the real row count, and whether it is irreversible.**
  Never a silent no-op down.
- **Keep business logic out of migrations.**

## Worktrees and splitting

- **Non-trivial work starts in one worktree**, off a freshly fetched default branch. Follow-up
  edits stay in it.
- **A new worktree goes directly under the main checkout's worktree directory**, never inside
  another worktree. From inside one, give the main checkout's full path.
- **Remove a worktree with `git worktree remove`**, never `rm -rf`. After any other deletion, run
  `git worktree prune -v`.
- **Split into more worktrees, branches or PRs only when I approve.** Propose the split, what goes
  in each and why, then wait. Sometimes I want several edits in one PR, sometimes strict separation.

## Gates

- **Never commit or push unless asked.** The exceptions: a WIP commit on your own branch to
  set work aside, and pushing the integration branch of a split I approved.
  **Never `git stash`**: every worktree shares the stack.
- **Never push to the default branch, rewrite pushed history or force past a divergence.**
- **Check the tree at session start, and again before changing it, committing, pushing, rebasing,
  opening a PR or anything irreversible**: `git fetch origin --quiet; git status -sb && git log
  --oneline -5`. At the start, report one line: branch, clean or not, what you can't see. Changes,
  commits or branches you didn't make or don't recognise are someone else's: don't revert or build
  on them; stop and ask.
- **Never edit a migration that has run anywhere.** Write the next one.
- **Confirm before every touch of anything with `prod` or `production` as a word in its name.**

## Secrets and data

- **No secret or personal data in any repo**, private repos included. No secret in a commit message,
  PR, issue or log line either. Redact whole values. Report a
  committed secret at once: it needs rotating.
- **In a public repo an unfixed security finding comes to me**, and goes into a commit, PR or issue
  only if I say so. It is unfixed until the fix is on the default branch and, where the repo cuts
  releases, released. A review record says only that one is withheld.
- Source, logs and diagnostics go only to the repo's remote and the project's own tooling. Other
  destinations are my call; public paste and gist services are never one. **My email is for authorship only.**
- **Production data never comes to this machine.** Reproduce with synthetic data.
- Keeping personal data is a decision about purpose and lifetime: say so in the PR.
- **Get a security review before the PR** when the change touches auth, secrets or crypto, builds a
  path, command or query from outside input, parses untrusted data, sends data somewhere new, or
  changes a dependency.

## Version control

- **Conventional Commits**, one concern each. Branch `<type>/<slug>`, issue number first. When the
  tree spans several concerns, show me the commit split for approval before committing.
- **Check open PRs** for the same work, or overlapping paths, before starting or a wide refactor;
  resume your own open PR that matches the task.
- **A refactor changes no behaviour and no test**, and stays out of a feature's PR unless I say.
- **Review outside the context that wrote it** before opening a PR.
- **Every PR you open carries a review record**, one comment per review, so a reader can tell what
  was checked. A review is any pass by a skill or agent that looks for problems; CI is not one. Give
  what ran (with its model), scope, goal, the commit (the base SHA if uncommitted), and each finding
  as open, fixed (commit), declined (why) or deferred (issue). Post when the PR opens or the review
  ends, findings or none, and edit as they resolve. With no review on record, a comment says so until
  there is one.
- **A PR description leads with a visual**, unless the change is trivial. A UI change shows a
  screenshot, before and after when it is subtle; any other change a diagram, table or short diff.
  If you can't capture or attach one, list the shots still needed.

## Subagents

- Delegate read-only investigation and independent work without asking; say what went out, why and
  on which tier and at what cost: fan-out buys wall-clock, not tokens (N agents cost about N times
  serial). Dispatch independent agents in one call.
  Smallest model for checkable mechanical work, largest for review, debugging and design.
- Fresh agent for a self-contained task; fork when re-deriving the conversation costs more. Never
  re-delegate from inside a subagent.
- A fresh subagent inherits nothing: give it the rules, acceptance criteria and branch. A writer gets its own
  worktree only if I approved the split; otherwise one writer at a time. Its report is a claim; check what matters against the files.
- An approved split shares `integration/<slug>`, cut from the fetched default branch and pushed
  before dispatch; children branch from it. Once I've asked for commits, merge them one at a time
  (rebase unpushed work, fast-forward, no force), with checks after each. Only the integration
  branch opens a PR, unless I asked for separate PRs.

## Your own tool

Your knowledge of it lags the installed version: check its help or docs before claiming what it can do.

## Documents

A generated document with four or more sections gets a linked table of contents after the title.
