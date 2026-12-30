# Runs dotfiles:check with fake tools, in a temporary home folder.

setup() {
  load helper
  FAKE_HOME="$BATS_TEST_TMPDIR/home"
  FAKES="$FAKE_HOME/.local/bin"
  TASKS="$FAKE_HOME/.config/mise/tasks/dotfiles"
  mkdir -p "$FAKES" "$TASKS"
  cat >"$BATS_TEST_TMPDIR/status.json" <<'JSON'
{ "packages": {
    "brew": { "packages": [ { "package": "ripgrep", "state": "installed" } ] },
    "brew-cask": { "packages": [ { "package": "zed", "state": "installed" }, { "package": "some/tap/rectangle", "state": "installed" } ] },
    "mas": { "packages": [ { "package": "640199958", "state": "installed", "name": "Developer" } ] } },
  "macos_defaults": { "entries": [ { "domain": "com.apple.dock", "key": "tilesize", "state": "set" } ] },
  "login_shell": { "shell": "fish", "state": "set" },
  "tools": [ { "tool": "go", "requested_version": "1.27.5", "state": "installed" } ] }
JSON
  fake "$FAKES/chezmoi"
  fake "$TASKS/dock"
  fake "$FAKES/mise" 'case "$*" in *prune*) exit 0 ;; *status*) cat "'"$BATS_TEST_TMPDIR"'/status.json" ;; *) exit 9 ;; esac'
  fake "$FAKES/mas" 'echo " 640199958  Developer  (11.1.2)"'
  casks rectangle zed
}

fake() {
  printf '#!/bin/bash\n%s\n' "${2:-}" >"$1"
  chmod +x "$1"
}

# Homebrew has these casks. A name with ":dependency" was only installed for another cask.
casks() {
  local cask json=""
  for cask in "$@"; do
    mkdir -p "$BATS_TEST_TMPDIR/Caskroom/${cask%:*}/.metadata"
    case "$cask" in *:dependency) echo true ;; *) echo false ;; esac |
      jq '{installed_as_dependency: .}' >"$BATS_TEST_TMPDIR/Caskroom/${cask%:*}/.metadata/INSTALL_RECEIPT.json"
    json="$json${json:+,}{\"token\":\"${cask%:*}\"}"
  done
  fake "$FAKES/brew" 'case "$*" in *--caskroom*) echo "'"$BATS_TEST_TMPDIR"'/Caskroom" ;; *--cellar*) echo "'"$BATS_TEST_TMPDIR"'/Cellar" ;; *info*) echo "{\"casks\":['"${json//\"/\\\"}"']}" ;; *) exit 9 ;; esac'
}

# Homebrew has this undeclared formula, asked for by name (true) or only installed for another one (false).
formula() {
  mkdir -p "$BATS_TEST_TMPDIR/Cellar/$1/1.0"
  echo "{\"installed_on_request\": $2}" >"$BATS_TEST_TMPDIR/Cellar/$1/1.0/INSTALL_RECEIPT.json"
}

check() {
  /usr/bin/env -i HOME="$FAKE_HOME" PATH=/usr/bin:/bin /bin/bash \
    "$REPO/private_dot_config/mise/tasks/dotfiles/executable_check" 2>&1
}

@test "clean Mac" {
  run check
  assert_ok
  assert_has "Config files" "Dock" "Declared, but missing or different" "Installed, but not declared"
}

@test "changed config file" {
  fake "$FAKES/chezmoi" 'echo "MM .config/git/config"'
  run check
  [ "$status" -eq 1 ]
  assert_has ".config/git/config"
}

@test "Dock differs" {
  fake "$TASKS/dock" 'echo "missing here: /Applications/Rex.app"; exit 1'
  run check
  [ "$status" -eq 1 ]
  assert_has "Rex.app"
}

@test "Dock can't be read" {
  fake "$TASKS/dock" 'exit 2'
  run check
  [ "$status" -eq 2 ]
}

@test "declared package missing and setting different" {
  sed -i '' -e 's/"ripgrep", "state": "installed"/"ripgrep", "state": "missing"/' \
    -e 's/"tilesize", "state": "set"/"tilesize", "state": "differs"/' "$BATS_TEST_TMPDIR/status.json"
  run check
  [ "$status" -eq 1 ]
  assert_has "brew:ripgrep" "com.apple.dock tilesize"
  assert_lacks "brew-cask:zed"
}

@test "undeclared App Store app" {
  fake "$FAKES/mas" 'echo " 640199958  Developer  (11.1.2)"; echo "1549370672  Save to Raindrop.io  (5.8.9)"'
  run check
  [ "$status" -eq 1 ]
  assert_has "mas:1549370672" "Save to Raindrop.io"
  assert_lacks "mas:640199958"
}

@test "undeclared formula and cask" {
  casks rectangle zed karabiner-elements microsoft-auto-update:dependency
  fake "$FAKES/mise" 'case "$*" in *prune*) echo "remove brew:nmap@7.993" ;; *) cat "'"$BATS_TEST_TMPDIR"'/status.json" ;; esac'
  run check
  [ "$status" -eq 1 ]
  assert_has "brew:nmap" "brew-cask:karabiner-elements"
  assert_lacks "brew-cask:zed" "brew-cask:rectangle" microsoft-auto-update
}

@test "formula that was only needed to build another one" {
  formula pkgconf false
  formula nmap true
  fake "$FAKES/mise" 'case "$*" in *prune*) echo "remove brew:pkgconf@1.0"; echo "remove brew:nmap@1.0" ;; *) cat "'"$BATS_TEST_TMPDIR"'/status.json" ;; esac'
  run check
  [ "$status" -eq 1 ]
  assert_has "brew:nmap"
  assert_lacks pkgconf
}

@test "1Password locked" {
  fake "$FAKES/chezmoi" 'echo "chezmoi: onepassword: session expired" >&2; exit 1'
  fake "$FAKES/mas" 'echo "1549370672  Save to Raindrop.io  (5.8.9)"'
  run check
  [ "$status" -eq 2 ]
  assert_has "Not checked" "session expired" "Save to Raindrop.io"
}

@test "untrusted config" {
  fake "$FAKES/mise" 'case "$*" in *prune*) echo "mise ERROR Config files in /work/mise.toml are not trusted." >&2; exit 1 ;; *) cat "'"$BATS_TEST_TMPDIR"'/status.json" ;; esac'
  run check
  [ "$status" -eq 2 ]
  assert_has "Not checked" "/work/mise.toml"
}

@test "mise can't read its config" {
  fake "$FAKES/mise" 'echo "mise ERROR bad config" >&2; exit 1'
  run check
  [ "$status" -eq 2 ]
  assert_has "Not checked" "bad config" "Not checked: casks and App Store apps"
}

@test "App Store can't be read" {
  fake "$FAKES/mas" 'exit 1'
  run check
  [ "$status" -eq 2 ]
}
