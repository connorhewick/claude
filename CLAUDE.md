# Working on claude-config

This repo is the source of a Claude Code config bundle. A session here edits the bundle; it is
governed by whatever `~/.claude/` holds, which is what `install.sh` last copied — not this tree.
`README.md` owns the layout and the ownership table: read the table before adding a fact.

## Where things install

`install.sh --target` selects the tool; `README.md` lists them. Every target but `claude`
takes `global-rules.md` alone. For `claude`:

- `claude-rules/global-rules.md` becomes `~/.claude/CLAUDE.md`. It carries no frontmatter and names
  no tool's commands.
- Each `claude-skills/<name>/` replaces `~/.claude/skills/<name>/`.
- `claude-settings/settings.json` is merged into `~/.claude/settings.json` one top-level key at
  a time, except `permissions`, whose `deny` and `ask` entries are added to the device's;
  `claude-settings/statusline.sh` goes to `~/.claude/statuslines/`. **This repo is
  public**: `check.sh` refuses a settings key outside its allowlist and any path named like a
  secret. Read a key's values before adding it to the allowlist.
- `claude-hooks/check-worktree-location.sh` goes to `~/.claude/hooks/`. `install.sh` names each
  hook it copies, and `claude-settings/settings.json` registers it as `hooks/<name>.sh`.
- This file installs nowhere.

## Changing the bundle

- **Run `./check.sh` after every edit.** It fails on a reference to a missing file, section or
  skill. `install.sh` won't install a tree
  that fails it.
- **Run `./Tests/test-install.sh` after editing `install.sh`.** It installs into temp directories only.
- **Run `./Tests/test-check-worktree-location.sh` after editing that hook.**
- **Refer to a section by its heading**, as `` `global-rules.md` §Gates ``, never by number. A
  number keeps resolving after a reorder, to the wrong section; `check.sh` rejects it.
- **A line earns a place in `global-rules.md`** only if a capable model could not work it out: a
  preference, an approval gate, an environment fact, with its reason where that isn't obvious.
  Keep the file near 100 lines and 6 KB, and re-check each line at a major model release.
- **Adding a fact another file already states**: don't. Add a pointer.
- **A skill's `allowed-tools` is a permission grant, not a sandbox**: it pre-approves those
  tools for the invoking turn so they don't prompt, and every other tool stays callable
  regardless. Write it as the set the skill's own steps need, never as a fence — `Bash(*)` in a
  read-only skill grants unprompted shell access rather than restricting it. `disallowed-tools`
  is the field that actually removes a tool.
- **Naming a slash command**: `install.sh` lists every one the bundle names. A rule that names a
  command the CLI doesn't have fails at the moment it is needed — delete the line rather than
  leave it.
- **A change reaches sessions only after `./install.sh` and a new session.** Confirm with
  `/context` there; this session keeps what it loaded at start.
- Without an `origin` remote, branch from local `main`; the worktree fetch has
  nothing to talk to.
