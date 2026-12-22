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
  commit, the PR body or the issue, including the handoff when work stops unfinished.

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
- **A published contract changes additively.** A breaking change is stated in the PR, with each
  consumer's migration path.
- **Record a decision where the agent will load it**, such as a rule scoped to those files: the
  ruling and why. Do this for a new dependency, a schema change or a choice between real options.

## Worktrees and splitting

- **Non-trivial work starts in one worktree**, off a freshly fetched default branch. Follow-up
  edits stay in it.
- **A new worktree goes directly under the main checkout's worktree directory**, never inside
  another worktree. From inside one, give the main checkout's full path.
- **Split into more worktrees, branches or PRs only when I approve.** Propose the split, what goes
  in each and why, then wait. Sometimes I want several edits in one PR, sometimes strict separation.

## Gates

- **Never commit or push unless asked.** The one exception is a WIP commit on your own branch to
  set work aside. **Never `git stash`**: every worktree shares the stack.
- **Never push to the default branch, rewrite pushed history or force past a divergence.**
- **Check the tree before changing it, and again before anything irreversible.** Changes, commits
  or branches you didn't make are someone else's: don't revert or build on them; stop and ask.
- **Never edit a migration that has run anywhere.** Write the next one.
- **Confirm before every touch of anything with `prod` or `production` as a word in its name.**

## Secrets and data

- **No secret or personal data in any repo**, private repos included. No secret in a commit message,
  PR, issue or log line either. Redact whole values. Report a
  committed secret at once: it needs rotating.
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
- **Check open PRs** for the same work, or overlapping paths, before starting or a wide refactor.
- **A refactor changes no behaviour and no test**, and stays out of a feature's PR unless I say.
- **Review outside the context that wrote it** before opening a PR.

## Subagents

- Delegate read-only investigation and independent work without asking; say what went out, why and
  on which tier.
  Smallest model for checkable mechanical work, largest for review, debugging and design.
- A subagent inherits nothing: give it the rules, acceptance criteria and branch. A writer gets its own
  worktree only if I approved the split; otherwise one writer at a time. Its report is a claim; check what matters against the files.
- An approved split, once I've asked for commits, merges onto one integration branch and one PR,
  unless I asked for separate PRs.

## Your own tool

Your knowledge of it lags the installed version: check its help or docs before claiming what it can do.

## Documents

A generated document with four or more sections gets a linked table of contents after the title.
