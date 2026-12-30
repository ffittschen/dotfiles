#!/usr/bin/env bash
# Sets up a new Mac: ./bootstrap.sh [work|personal]
# Every step can be repeated. After a failure, fix the cause and start it again.

set -eufo pipefail

mise_version="v2026.12.21"
mise_installer_sha256="5adcd18f262141d12b7d192c0c0828377dcb7506eefdf73d58f9fe4db61efcba"
# Homebrew's installer package is signed by its lead maintainer Patrick Linnane.
homebrew_team_id="927JGANW46"

repo="$HOME/.local/share/chezmoi"
mise="$HOME/.local/bin/mise"
brew_prefix="${HOMEBREW_PREFIX:-/opt/homebrew}"
testing=false
[ "${DOTFILES_TEST:-}" != 1 ] || testing=true
# After the system's own folders, so that macOS tools win until the shells are set up.
export PATH="$PATH:$HOME/.local/bin:$HOME/.local/share/mise/shims:$brew_prefix/bin:$brew_prefix/sbin"

step() { printf '\n==> %s\n' "$*"; }
fail() {
  printf '%s\n' "$*" >&2
  exit 1
}
chezmoi() { "$mise" exec chezmoi -- chezmoi "$@"; }

[ "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)" = "$(cd "$repo" 2>/dev/null && pwd -P)" ] ||
  fail "Clone the dotfiles repo to $repo and run bootstrap.sh from there."

kind="${1:-}"
if [ -z "$kind" ] && [ -t 0 ]; then
  read -r -p "Is this Mac for work or personal use? [work/personal] " kind
fi
case "$kind" in
  work) answers="work=true,personal=false,headless=false" ;;
  personal) answers="work=false,personal=true,headless=false" ;;
  *) fail "Say whether this Mac is work or personal: ./bootstrap.sh work" ;;
esac

downloads="$(mktemp -d)"
trap 'rm -rf "$downloads"' EXIT
download() { curl -fsSL --retry 5 --retry-all-errors -o "$downloads/$1" "$2"; }

if ! command -v brew >/dev/null; then
  step "Installing Homebrew"
  download Homebrew.pkg https://github.com/Homebrew/brew/releases/latest/download/Homebrew.pkg
  signature="$(pkgutil --check-signature "$downloads/Homebrew.pkg")" ||
    fail "Homebrew's installer package has no valid signature."
  case "$signature" in
    *"signed by a developer certificate issued by Apple for distribution"*"Developer ID Installer: "*"($homebrew_team_id)"*) ;;
    *) fail "Homebrew's installer package isn't signed by Homebrew:
$signature" ;;
  esac
  sudo installer -pkg "$downloads/Homebrew.pkg" -target /
fi

if [ ! -x "$mise" ]; then
  step "Installing mise"
  download mise-install.sh "https://github.com/jdx/mise/releases/download/$mise_version/install.sh"
  echo "$mise_installer_sha256  $downloads/mise-install.sh" | shasum -a 256 --check --quiet ||
    fail "mise's installer doesn't have the expected checksum."
  MISE_VERSION="$mise_version" bash "$downloads/mise-install.sh"
fi
# Also when an earlier run stopped before the update.
case "v$("$mise" --version)" in
  "$mise_version "*) "$mise" self-update --yes ;;
esac

step "Preparing the $kind configuration"
chezmoi init --promptBool "$answers"
case "$(chezmoi data --format json | tr -d ' \n')" in
  *'"work":true'*) actual=work ;;
  *) actual=personal ;;
esac
[ "$actual" = "$kind" ] ||
  fail "This Mac is already set up as $actual. To change that, run:
  ~/.local/bin/mise exec chezmoi -- chezmoi init --data=false"
chezmoi apply --exclude=scripts "$HOME/.config/mise"

step "Installing packages"
"$mise" bootstrap packages apply --yes --manager brew
# mise 2026.12.22 can't link Arq's command line tool, because Arq comes as an installer package.
if [ "$kind" = personal ] && ! brew list --cask arq >/dev/null 2>&1; then
  brew install --cask arq
fi
"$mise" bootstrap packages apply --yes --manager brew-cask

step "Installing tools and applying macOS settings"
"$mise" bootstrap --skip packages --yes
# macOS reads the region from a second file, .GlobalPreferences_m.plist. On a new Mac, mise doesn't update that one.
defaults write NSGlobalDomain AppleLocale -string "en_US@rg=dezzzz"

if ! command -v claude >/dev/null; then
  step "Installing Claude Code"
  "$mise" exec claude@latest -- claude install
fi

if ! $testing && [ -z "$(op account list 2>/dev/null || true)" ]; then
  step "Sign in"
  cat <<'MESSAGE'
1. Open 1Password and sign in. In Settings > Developer, turn on the SSH agent
   and the integration with 1Password CLI.
2. Open the App Store and sign in.
MESSAGE
  if [ -t 0 ]; then read -r -p "Press Return when both are done. " _; fi
  [ -n "$(op account list 2>/dev/null || true)" ] ||
    fail "1Password CLI has no account yet. Finish the two steps above, then start bootstrap.sh again."
fi

step "Applying the dotfiles"
chezmoi apply

if ! $testing; then
  step "Installing App Store apps"
  "$mise" bootstrap packages apply --yes --manager mas

  if ! gh auth status >/dev/null 2>&1; then
    printf '\nSign in to GitHub, then add the stacked PR extension:\n  gh auth login && gh extension install github/gh-stack\n'
  else
    case "$(gh extension list)" in
      *github/gh-stack*) ;;
      *) gh extension install github/gh-stack ;;
    esac
  fi
fi

step "Done. README.md lists what's left to do by hand. Log out and in again to use all settings."
