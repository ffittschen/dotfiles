# Runs bootstrap.sh in a temporary home folder with fake tools that only log how they were called.

setup() {
  load helper
  FAKES="$BATS_TEST_TMPDIR/fakes"
  FAKE_HOME="$BATS_TEST_TMPDIR/home"
  LOG="$BATS_TEST_TMPDIR/log"
  mkdir -p "$FAKES" "$FAKE_HOME/.local/bin" "$FAKE_HOME/.local/share/chezmoi"
  cp "$REPO/bootstrap.sh" "$FAKE_HOME/.local/share/chezmoi/"
  : >"$LOG"

  # curl saves "changed" as the file it is asked for.
  fake curl 'while [ $# -gt 0 ]; do if [ "$1" = -o ]; then echo changed >"$2"; fi; shift; done'
  fake sudo 'exec "$@"'
  fake installer
  fake defaults
  fake op 'echo account'
  fake gh
  # `chezmoi data` answers with the kind given in KIND.
  fake chezmoi 'if [ "$3" = data ] || [ "$1" = data ]; then echo "{\"work\": $([ "$KIND" = work ] && echo true || echo false)}"; fi'
  signed_by 927JGANW46
}

fake() {
  printf '#!/bin/bash\necho "%s $*" >>"%s"\n%s\n' "$1" "$LOG" "${2:-}" >"$FAKES/$1"
  chmod +x "$FAKES/$1"
}

signed_by() {
  fake pkgutil "echo '   Status: signed by a developer certificate issued by Apple for distribution'
echo '    1. Developer ID Installer: Somebody ($1)'"
}

# A Mac that already has Homebrew and mise. The fake mise runs what follows `exec … --`.
with_homebrew() { fake brew; }
with_mise() {
  fake mise 'if [ "$1" = exec ]; then while [ "$1" != -- ]; do shift; done; shift; [ "$1" = claude ] || exec "$@"; fi'
  mv "$FAKES/mise" "$FAKE_HOME/.local/bin/mise"
}

bootstrap() {
  /usr/bin/env -i HOME="$FAKE_HOME" USER="$USER" PATH="$FAKES:/usr/bin:/bin:/usr/sbin:/sbin" KIND="${KIND:-work}" \
    HOMEBREW_PREFIX="$BATS_TEST_TMPDIR/homebrew" DOTFILES_TEST="${DOTFILES_TEST:-}" \
    /bin/bash "$FAKE_HOME/.local/share/chezmoi/bootstrap.sh" "$@" </dev/null
}

read_log() { run cat "$LOG"; }

@test "wrong checksum stops" {
  with_homebrew
  printf 'touch "%s/installer-ran"\n' "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/evil"
  fake curl 'while [ $# -gt 0 ]; do if [ "$1" = -o ]; then cp "'"$BATS_TEST_TMPDIR"'/evil" "$2"; fi; shift; done'
  run bootstrap work
  assert_fails
  [ ! -e "$BATS_TEST_TMPDIR/installer-ran" ]
  read_log
  assert_has "releases/download/v"
  assert_lacks chezmoi
}

@test "wrong Homebrew signature stops" {
  with_mise
  signed_by ABCDE12345
  run bootstrap work
  assert_fails
  assert_has "Homebrew"
  read_log
  assert_has "pkgutil --check-signature"
  assert_lacks "installer -pkg" sudo
}

@test "the right Homebrew signature installs it" {
  with_mise
  run bootstrap work
  assert_ok
  read_log
  assert_has "Homebrew.pkg" "installer -pkg"
}

@test "finished steps are skipped" {
  with_homebrew
  with_mise
  run bootstrap work
  assert_ok
  read_log
  assert_lacks curl self-update "installer -pkg"
  assert_has "bootstrap packages apply --yes --manager brew" "--manager mas" "claude install" "chezmoi init" "work=true,personal=false"
}

@test "the region is written once more, with the value from the mise config" {
  with_homebrew
  with_mise
  run bootstrap work
  assert_ok
  region="$(sed -n 's/^AppleLocale = "\(.*\)"$/\1/p' "$REPO/private_dot_config/mise/conf.d/machine.toml.tmpl")"
  run grep -A 1 "^mise bootstrap --skip packages --yes" "$LOG"
  assert_has "defaults write NSGlobalDomain AppleLocale -string $region"
}

@test "a second run repeats a mise update that failed" {
  with_homebrew
  pin="$(sed -n 's/^mise_version="v\(.*\)"$/\1/p' "$REPO/bootstrap.sh")"
  fake mise 'if [ "$1" = --version ]; then echo "'"$pin"' macos-arm64 (2026-12-28)"; fi
if [ "$1" = exec ]; then while [ "$1" != -- ]; do shift; done; shift; [ "$1" = claude ] || exec "$@"; fi'
  mv "$FAKES/mise" "$FAKE_HOME/.local/bin/mise"
  run bootstrap work
  assert_ok
  read_log
  assert_has "mise self-update --yes"
  assert_lacks curl
}

@test "a second run repeats no installer" {
  with_homebrew
  with_mise
  fake claude
  fake gh 'if [ "$1 $2" = "extension list" ]; then echo "gh stack	github/gh-stack	v0.3.0"; fi'
  run bootstrap work
  assert_ok
  read_log
  assert_lacks "claude install" "extension install"
}

@test "Homebrew installs Arq on a personal Mac before mise gets to it" {
  with_mise
  fake brew '[ "$1" != list ]'
  KIND=personal run bootstrap personal
  assert_ok
  run grep -A 1 "^brew install --cask arq" "$LOG"
  assert_ok
  assert_has "bootstrap packages apply --yes --manager brew-cask"
}

@test "Homebrew doesn't install Arq again, or on a work Mac" {
  with_mise
  with_homebrew
  KIND=personal run bootstrap personal
  assert_ok
  fake brew '[ "$1" != list ]'
  KIND=work run bootstrap work
  assert_ok
  read_log
  assert_lacks "brew install"
}

@test "test mode skips sign-in parts" {
  with_homebrew
  with_mise
  DOTFILES_TEST=1 run bootstrap work
  assert_ok
  read_log
  assert_lacks "--manager mas" "gh extension" "op "
}

@test "without a kind and without a terminal it stops" {
  with_homebrew
  with_mise
  run bootstrap
  assert_fails
  assert_has "work or personal"
  read_log
  assert_lacks chezmoi
}

@test "a Mac set up as the other kind stops" {
  with_homebrew
  with_mise
  KIND=personal run bootstrap work
  assert_fails
  assert_has "set up as personal" "~/.local/bin/mise exec chezmoi -- chezmoi init --data=false"
  read_log
  assert_lacks "chezmoi apply" "packages apply"
}

@test "without 1Password it stops before the files that need it" {
  with_homebrew
  with_mise
  fake op
  run bootstrap work
  assert_fails
  assert_has "1Password" "start bootstrap.sh again"
  read_log
  assert_has "bootstrap packages apply"
  assert_lacks "--manager mas"
}
