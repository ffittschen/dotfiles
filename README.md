# Dotfiles

My public dotfiles, and one script that sets up a new Mac for work or personal use.

- [chezmoi](https://www.chezmoi.io) keeps the config files.
- [mise](https://mise.jdx.dev) installs apps and tools and applies macOS settings, from [its config](private_dot_config/mise).

## Set up a new Mac

It needs Apple silicon and an administrator account.

1. In System Settings > Privacy & Security > Full Disk Access, turn on Terminal. Some Safari and accessibility settings can't be changed without it.
2. Install Apple's command line tools, and wait until they're done:

   ```bash
   xcode-select --install
   ```

3. Clone this repo and start the setup:

   ```bash
   git clone https://github.com/ffittschen/dotfiles.git ~/.local/share/chezmoi
   ~/.local/share/chezmoi/bootstrap.sh work      # or: personal
   ```

4. The script stops once and asks you to sign in to 1Password and the App Store.
5. Log out and in again.

If a step fails, fix the cause and start the script again. It skips what's already done.

### By hand

- Install [Rex](https://superlogical.com) and [Mud](https://github.com/joseph/mud). Homebrew doesn't have them.
- Install Xcode with `xcodes install --latest`.
- Give Rex Full Disk Access, as above for Terminal.
- Run `gh auth login`, then `gh extension install github/gh-stack`.
- Run `chezmoi apply` afterwards. The Dock picks up the new apps.

## Daily use

| Command | What it does |
|---|---|
| `mise run dotfiles:check` | Shows where this Mac differs from the repo. It changes nothing. |
| `chezmoi diff`, then `chezmoi apply` | Previews, then applies config files and the Dock |
| `mise bootstrap` | Installs missing packages and tools, and applies macOS settings |
| `mise run dotfiles:dock` | Rebuilds the Dock from [the list](.chezmoidata/dock.yaml) |
| `bu` | Updates everything from Homebrew |
| `mise upgrade` | Updates the tools in `~/.config/mise/config.toml`. Bring the new versions back with `chezmoi re-add ~/.config/mise/config.toml`. |
| `bats test` | Checks the repo for both kinds of Mac |

Packages for both kinds of Mac are in [machine.toml](private_dot_config/mise/conf.d/machine.toml.tmpl), the rest in [config.work.toml](private_dot_config/mise/config.work.toml) and [config.personal.toml](private_dot_config/mise/config.personal.toml). Something only one Mac needs goes into an untracked file in `~/.config/mise/conf.d/`.
