setup() { load helper; }

@test "init without a terminal or answers fails" {
  run init_data ""
  assert_fails
}

@test "init accepts answers without a terminal" {
  run init_data "work=true,personal=false,headless=false"
  assert_ok
  assert_has "work: true" "personal: false" "headless: false" "test: false"
  assert_lacks ephemeral ruby_version node_version
}

@test "both or neither kind is refused" {
  run init_data "work=true,personal=true,headless=false"
  assert_fails
  assert_has "either work or personal"
  run init_data "work=false,personal=false,headless=false"
  assert_fails
  assert_has "either work or personal"
}

@test "stored answers for neither kind can be corrected" {
  run init_data "work=false,personal=false,headless=false"
  assert_has "chezmoi init --data=false"
}

@test "only files for the home folder are deployed" {
  local file
  use_kind work
  run test_chezmoi managed
  assert_ok
  for file in README.md AGENTS.md bootstrap.sh renovate.json test; do
    if grep -qx "$file" <<<"$output"; then echo "deployed: $file"; return 1; fi
  done
}

@test "known personal Macs need no answers" {
  DOTFILES_HOSTNAME=Mandalore run init_data ""
  assert_ok
  assert_has "personal: true" "work: false"
}

@test "git identity renders without 1Password in test mode" {
  local kind file
  for kind in work personal; do
    for file in .config/git/config .config/git/allowed_signers; do
      run render "$kind" "$file"
      assert_ok
      assert_has "test@example.com"
    done
  done
}

# chezmoi runs the script again whenever its text changes.
@test "the Claude plugin script doesn't depend on the order of PATH" {
  local home="$BATS_TEST_TMPDIR/home" script=.chezmoiscripts/50-install-claude-plugins.sh one other
  use_kind work
  run test_chezmoi cat "$home/$script"
  assert_has "Claude Code is installed: false"
  mkdir -p "$home/.local/bin" "$home/shims"
  printf '#!/bin/bash\n' | tee "$home/.local/bin/claude" >"$home/shims/claude"
  chmod +x "$home/.local/bin/claude" "$home/shims/claude"
  one="$(PATH="$home/.local/bin:$home/shims:$PATH" test_chezmoi cat "$home/$script")"
  other="$(PATH="$home/shims:$home/.local/bin:$PATH" test_chezmoi cat "$home/$script")"
  [ "$one" = "$other" ]
  run echo "$one"
  assert_has "Claude Code is installed: true"
}
