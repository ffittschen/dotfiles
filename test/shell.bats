setup() { load helper; }

@test "no config mentions removed tools" {
  local kind file
  for kind in work personal; do
    for file in .bash_profile .zshrc .config/fish/config.fish; do
      run render "$kind" "$file"
      assert_ok
      if grep -inE 'otty|lm ?studio|peon|iterm|bashcompinit|bin/mc' <<<"$output"; then return 1; fi
    done
  done
}

@test "shell files parse" {
  local kind
  for kind in work personal; do
    render "$kind" .bash_profile >"$BATS_TEST_TMPDIR/profile"
    bash -n "$BATS_TEST_TMPDIR/profile"
    render "$kind" .zshrc >"$BATS_TEST_TMPDIR/zshrc"
    zsh -n "$BATS_TEST_TMPDIR/zshrc"
    render "$kind" .config/fish/config.fish >"$BATS_TEST_TMPDIR/config.fish"
    fish -n "$BATS_TEST_TMPDIR/config.fish"
  done
}

@test "fish conf.d files parse" {
  local file
  deploy work
  for file in "$BATS_TEST_TMPDIR"/home/.config/fish/conf.d/*.fish; do fish -n "$file"; done
}

@test "a new bash login finds mise" {
  deploy work
  run in_new_login /bin/bash -lc 'command -v mise'
  assert_ok
  assert_has "/.local/bin/mise"
  assert_lacks "not found"
}

@test "a new fish login has the brew abbreviations" {
  local brew_bin
  brew_bin="$(dirname "$(command -v brew)")" || skip "needs Homebrew"
  deploy work
  run in_new_login "$brew_bin/fish" -lic 'abbr --show'
  assert_ok
  assert_has "-- bu " "-- ls "
}

@test "bash still loads bashrc" {
  run render work .bash_profile
  assert_ok
  assert_has '. "$HOME/.bashrc"'
}

@test "bu needs brew" {
  run grep -B1 'abbr --add -g bu ' "$REPO/private_dot_config/fish/conf.d/abbreviations.fish"
  assert_ok
  assert_has "if type -q brew"
}

@test "removed files are listed" {
  run cat "$REPO/.chezmoiremove"
  assert_ok
  [ "$output" = ".iterm2_shell_integration.fish
.config/fish/fish_plugins
.config/fish/functions/fisher.fish
.config/fish/functions/posix-source.fish
.config/fish/completions/fisher.fish
.config/fish/completions/mc.fish
.gnupg/gpg.conf
.gnupg/gpg-agent.conf" ]
}

@test "applying deletes the removed files" {
  local kind file
  for kind in work personal; do
    use_kind "$kind"
    while read -r file; do
      mkdir -p "$(dirname "$BATS_TEST_TMPDIR/home/$file")"
      echo old >"$BATS_TEST_TMPDIR/home/$file"
    done <"$REPO/.chezmoiremove"
    test_chezmoi apply --force --exclude=scripts
    while read -r file; do
      [ ! -e "$BATS_TEST_TMPDIR/home/$file" ] || { echo "still there on $kind: $file"; return 1; }
    done <"$REPO/.chezmoiremove"
  done
}
