# The oldest mise the config has to work on, because some repos pin it and install it over a newer one.
OLD_MISE_VERSION="2026.10.25"
OLD_MISE_SHA256="8a3ef00765b009278197aba627ac00d6e9c63f6aeb04d4f4b2cfe0e59ddc2fd6"

setup_file() {
  local cache="$BATS_TEST_DIRNAME/.cache" file
  file="$cache/mise-$OLD_MISE_VERSION"
  mkdir -p "$cache"
  if [ ! -x "$file" ]; then
    curl -fsSL --retry 3 -o "$file.part" \
      "https://github.com/jdx/mise/releases/download/v$OLD_MISE_VERSION/mise-v$OLD_MISE_VERSION-macos-arm64"
    echo "$OLD_MISE_SHA256  $file.part" | shasum -a 256 --check --quiet
    chmod +x "$file.part"
    mv "$file.part" "$file"
  fi

  # Four status runs, side by side: both kinds of Mac on the installed and on the oldest mise.
  load helper
  local kind
  for kind in work personal; do
    save_status "$kind" new "$HOME/.local/bin/mise" &
    save_status "$kind" old "$file" &
  done
  wait
}

save_status() {
  local BATS_TEST_TMPDIR="$BATS_FILE_TMPDIR/$1-$2" MISE_BIN="$3"
  mkdir -p "$BATS_TEST_TMPDIR"
  { deploy "$1" && in_new_login "$BATS_TEST_TMPDIR/home/.local/bin/mise" bootstrap status; } \
    >"$BATS_FILE_TMPDIR/$1-$2.out" 2>&1
  echo "$?" >"$BATS_FILE_TMPDIR/$1-$2.exit"
}

# Load a saved status run into $output and $status.
machine_status() {
  output="$(cat "$BATS_FILE_TMPDIR/$1-$2.out")"
  status="$(cat "$BATS_FILE_TMPDIR/$1-$2.exit")"
}

setup() { load helper; }

# Every "brew:" or "brew-cask:" name declared for either kind of Mac, without the prefix.
declared() {
  { render work .config/mise/conf.d/machine.toml
    render work .config/mise/config.work.toml
    render personal .config/mise/config.personal.toml
  } | sed -n "s/^\"$1:\(.*\)\" = .*/\1/p" | sort -u
}

@test "config loads without warnings" {
  local kind version
  for kind in work personal; do
    for version in new old; do
      machine_status "$kind" "$version"
      assert_ok
      assert_has "brew:ripgrep" "com.apple.dock tilesize" "com.apple.Safari.SandboxBroker ShowDevelopMenu" "login_shell"
      assert_lacks WARN ERROR
    done
  done
}

@test "work and personal differ" {
  machine_status work new
  assert_has "brew:awscli" "teams-cli"
  assert_lacks "brew-cask:arq" swiftlint
  machine_status personal new
  assert_has "brew-cask:arq" swiftlint
  assert_lacks "brew:awscli" "teams-cli"
}

@test "left-out packages are absent" {
  local kind
  for kind in work personal; do
    machine_status "$kind" new
    assert_ok
    assert_has "brew:ripgrep"
    assert_lacks fisher ncdu markedit pdf-expert 1549370672
  done
}

@test "formula names exist" {
  declared brew >"$BATS_TEST_TMPDIR/names"
  [ -s "$BATS_TEST_TMPDIR/names" ]
  HOMEBREW_NO_AUTO_UPDATE=1 xargs brew info --formula --json=v2 <"$BATS_TEST_TMPDIR/names" >/dev/null
}

@test "cask names exist" {
  declared brew-cask >"$BATS_TEST_TMPDIR/names"
  [ -s "$BATS_TEST_TMPDIR/names" ]
  HOMEBREW_NO_AUTO_UPDATE=1 xargs brew info --cask --json=v2 <"$BATS_TEST_TMPDIR/names" >/dev/null
}

@test "App Store apps exist" {
  local id pids=()
  for id in $(declared mas); do
    mas info "$id" >/dev/null 2>&1 || { echo "$id"; false; } &
    pids+=("$!")
  done
  [ "${#pids[@]}" -gt 10 ]
  for id in "${pids[@]}"; do wait "$id"; done
}

@test "settings keep the user's values" {
  run render work .config/mise/conf.d/machine.toml
  assert_ok
  assert_has "AutoFillPasswords = true" "EnableTilingByEdgeDrag = false" \
    "EnableTopTilingByEdgeDrag = false" "EnableTilingOptionAccelerator = false" 'host = "current"'
}
