setup() { load helper; }

git_config() { render "$1" .config/git/config >"$BATS_TEST_TMPDIR/gitconfig"; }
setting() { git config --file "$BATS_TEST_TMPDIR/gitconfig" --get "$1"; }
ssh_config() { render "$1" .ssh/config >"$BATS_TEST_TMPDIR/ssh_config"; }

@test "git settings" {
  local kind key value
  for kind in work personal; do
    git_config "$kind"
    while read -r key value; do
      run setting "$key"
      [ "$output" = "$value" ] || { echo "$kind $key: '$output', expected '$value'"; return 1; }
    done <<'SETTINGS'
core.editor zed --wait
diff.algorithm histogram
rerere.enabled true
remote.pushDefault origin
merge.conflictStyle zdiff3
push.autoSetupRemote true
branch.sort -committerdate
tag.sort version:refname
SETTINGS
  done
}

@test "removed git settings" {
  local kind key
  for kind in work personal; do
    git_config "$kind"
    for key in core.mergeoptions diff.compactionheuristic core.excludesfile core.commitGraph color.ui \
      push.default core.attributesfile core.trustctime help.autocorrect apply.whitespace; do
      run setting "$key"
      assert_fails
    done
  done
}

@test "signing is unchanged" {
  local kind
  for kind in work personal; do
    git_config "$kind"
    [ "$(setting commit.gpgsign)" = true ]
    [ "$(setting gpg.format)" = ssh ]
  done
}

@test "agent worktrees are ignored" {
  run render work .config/git/ignore
  assert_ok
  assert_has "**/.claude/worktrees/"
}

@test "ssh settings" {
  local kind
  for kind in work personal; do
    ssh_config "$kind"
    run cat "$BATS_TEST_TMPDIR/ssh_config"
    assert_lacks AddKeysToAgent UseKeychain
    assert_has "ControlPath ~/.ssh/sockets/%C"
    run ssh -G -F "$BATS_TEST_TMPDIR/ssh_config" example.com
    assert_ok
    assert_has "controlpersist 600" "serveraliveinterval 30" "/.ssh/sockets/"
  done
}

@test "ssh socket folder is private" {
  use_kind work
  test_chezmoi apply --force --exclude=scripts "$BATS_TEST_TMPDIR/home/.ssh"
  [ "$(stat -f %Lp "$BATS_TEST_TMPDIR/home/.ssh/sockets")" = 700 ]
}

@test "github port" {
  ssh_config work
  run ssh -G -F "$BATS_TEST_TMPDIR/ssh_config" github.com
  assert_has "port 443" "hostname ssh.github.com"
  ssh_config personal
  run ssh -G -F "$BATS_TEST_TMPDIR/ssh_config" github.com
  assert_has "port 22" "hostname github.com"
}
