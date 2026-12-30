# AGENTS.md

## Overview

Public dotfiles for a work and a personal Mac. chezmoi deploys the config files in this repo to `~/`. mise installs packages and tools and applies macOS settings. `bootstrap.sh` connects the two on a new Mac.

The repo is public: no secrets, work emails, or internal repo or tool names.

## Commands

```bash
chezmoi diff              # Preview pending changes
chezmoi apply -n -v       # Dry-run
chezmoi apply             # Apply to ~/
chezmoi re-add <file>     # Sync actual → source (plain files only, NOT .tmpl)
mise run dotfiles:check   # Show where this Mac differs from the repo
bats test                 # Render everything for both kinds of Mac and check it
shellcheck bootstrap.sh
```

## Where things go

| What | Where |
|---|---|
| Tools for both Macs | `private_dot_config/mise/config.toml` |
| Packages, macOS settings, login shell for both Macs | `private_dot_config/mise/conf.d/machine.toml.tmpl` |
| Packages and tools for one kind of Mac | `private_dot_config/mise/config.work.toml`, `config.personal.toml`, selected by `miserc.toml.tmpl` |
| Dock contents | `.chezmoidata/dock.yaml` |
| Deployed files that should disappear | `.chezmoiremove` |
| Anything internal, or only for one Mac | Untracked: `~/.config/mise/conf.d/*.toml`, `~/.config/zed/settings.local.json`, other fish functions |

## Template Data

Defined in `.chezmoi.yaml.tmpl`:

- `.work` / `.personal` — machine type booleans (with corresponding `.work_vault` / `.personal_vault` 1Password vault IDs).
  A machine is exactly one of the two. Unknown machines are asked; without a terminal, pass `--promptBool work=true,personal=false,headless=false`. Stored answers win over that; `chezmoi init --data=false` asks again.
- `.headless` — no screen and keyboard
- `.test` — true only when `chezmoi init` ran with `DOTFILES_TEST=1`. Templates must not call 1Password then; they use `test@example.com`.

Run `chezmoi init` after every change to `.chezmoi.yaml.tmpl`, or templates get the old data.

## Key Conventions

- Templates (`.tmpl`) cannot use `chezmoi re-add` — edit source directly.
- `modify_` prefix = script receiving current file on stdin, outputting merged result (used by `dot_claude/modify_settings.json` to preserve machine-local hooks/permissions).
- Git config at `private_dot_config/git/config.tmpl` uses `onepasswordDetailsFields` for email.
- The mise config has to work on mise 2026.10.25, so use `[bootstrap.macos.*]`, not `[bootstrap.settings.macos.*]`.
- In `.chezmoiignore`, a new public fish function needs its own `!` line.
- No download is piped into a shell. `bootstrap.sh` checks a checksum or signature first.
- In bats tests, use the `assert_*` helpers. macOS's bash 3.2 ignores a failing `[[ ]]` in the middle of a test.
