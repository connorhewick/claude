---
paths:
  - "**/*.{ts,tsx,mts,cts,js,jsx,mjs,cjs,vue,svelte,py,swift,m,mm,go,rs,java,kt,kts,scala,rb,c,h,cc,cpp,cxx,hh,hpp,cs,php,dart,lua,zig,ex,exs,sh,bash,zsh,sql}"
---

# Writing code

Loads when a code file is read.

## Design

- **Extend rather than modify where the behaviour is published or the call sites are out of
  reach** (`contracts.md` says which). Inside that boundary, change the code in place: a new path
  beside a working one leaves two, and the old one never goes away.
- **No abstraction ahead of its consumer.** Before adding an interface or generic, write the
  signature of the code that will accept it. One implementer and no test seam is speculative.
- **Presentation chooses what to show; derivation is a rule.** Filtering a list in a view is
  selection. Dates, money, progress and any maths with cases are rules: put them where they can
  be tested as pure functions.

## Errors

- **Fail closed.** When a check can't complete, the answer is no.
- **Catch where you can act**: retry, fall back, translate, refuse. Never swallow — an empty
  `catch`, or a default returned from one, hides a defect.

## Concurrency and time

- **Anything that can be retried will be.** A write a client can repeat is idempotent or carries
  an idempotency key.
- **Read-then-write across a boundary is a race.** Use the store's atomic form: conditional
  update, unique constraint, compare-and-swap.
- **Every wait has a timeout.** A retry needs backoff, jitter and a cap, and only on a failure
  that could succeed later. Never sleep to synchronise; wait on the condition.

## Debugging

- **Diagnose before editing.** Reproduce on demand from a command, on the smallest input. If it
  won't reproduce, say so and label conclusions as inferred.
- **One hypothesis at a time**, stated as *X causes the symptom because Y*, with a check that
  could falsify it. Three ruled out: stop and re-plan.
- **Fix where the wrong value is created, not where it is noticed.** The reproduction becomes
  the test. Report symptom, cause, fix, test, and what was ruled out.

## Logging

- Log at the boundary, not in the loop: entry, exit with outcome and duration, each external call.
  Structured fields carrying the correlation and entity identifiers.
- A number you alert on is a metric and a fact you must prove is an audit record. Neither is a
  log line.

## Write code that needs no comment

Make the code say what a comment would have said; `code.md` §Add no comments says where the
rest goes.

- **A name says what a thing is or does**, in the domain's words: `overdueInvoices`, not `list2`
  or `data`; `retryAfterRateLimit()`, not `handle()`. A boolean reads as a question
  (`isExpired`, `hasRetried`). Abbreviate only what the codebase already abbreviates. Casing,
  prefixes and module shape follow the surrounding code (`global-rules.md` §How I work).
- **When you reach for a comment that says what, change the code instead**: rename, extract a
  named function, or give the literal a named constant.
- **Plain syntax over clever.** Use the construct a reader parses on first read: an `if` over a
  nested ternary, a loop over a chained one-liner doing three jobs, a named intermediate over an
  expression nested three deep. No exotic operators, implicit coercion or language tricks a
  reviewer would have to look up. Terse is not concise; it moves the work to the reader.
- **One job per function.** A name that needs "and" names two functions.
- The test: a reviewer new to the file can say what each line does from the code alone.

**Why (2026-12-17):** Connor's rule of thumb: write code that doesn't need comments, made
self-explanatory through naming and clarity, avoiding terse and exotic syntax. A comment goes
stale without failing anything; a name is read at every use.

## Add no comments

New code adds no comments. What a comment would have carried goes where it is checked or loads:

- **A contract the code can express** (a unit, a precondition, an allowed range) goes into a
  name, a type, an assertion or a test.
- **A decision the code can't express** (framework behaviour a reviewer can't re-derive, why an
  attractive fix is wrong, an external constraint) goes in a decision record: the repo's ADR
  folder if it keeps one, else a path-scoped rule (`rules-authoring.md`) that loads with the code.
- **Work left undone** (a TODO, a workaround) goes in an issue.
- Not comments for this rule: shebangs, tool directives, license headers, and whatever the repo's
  `.comment-ratchet` exempts. A repo with a `.comment-baseline` enforces the rest in its checks.
- Leave an existing comment alone unless the change makes it wrong, then delete it. Clearing them
  in bulk is the `delete-comments` skill. Don't add one while tidying another.

**Why (2026-12-17):** Connor's rule: a comment is a tautology, an excuse that lets a hacky
implementation spread, stale, or a decision record. Only the decision is worth keeping, and
inline it neither loads for the next session nor fails when it goes wrong.
