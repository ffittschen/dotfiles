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
