setup() { load helper; }

zed() { render "$1" .config/zed/settings.json; }

@test "no internal names" {
  run git -C "$REPO" grep -niI sixt -- . ':!test/public.bats'
  [ "$output" = ".chezmoiignore:7:.config/mise/conf.d/sixt.toml" ] || { echo "$output"; return 1; }
}

@test "zed without a local file" {
  local kind
  for kind in work personal; do
    run zed "$kind"
    assert_ok
    jq -e '.buffer_font_family' <<<"$output"
    assert_lacks "LLM Gateway" language_models
  done
}

@test "zed with a local file" {
  mkdir -p "$BATS_TEST_TMPDIR/home/.config/zed"
  cat >"$BATS_TEST_TMPDIR/home/.config/zed/settings.local.json" <<'JSON'
// Only on this Mac
{ "agent": { "dock": "bottom" }, "language_models": { "local": { "url": "http://localhost" } }, }
JSON
  run zed work
  assert_ok
  jq -e '.agent.dock == "bottom" and .agent.show_turn_stats and .language_models.local.url == "http://localhost"' <<<"$output"
}

@test "herdr has no tsk shortcuts" {
  run render work .config/herdr/config.toml
  assert_ok
  assert_has catppuccin
  assert_lacks tsk
}

@test "shared config is deployed on both kinds" {
  local kind file
  for kind in work personal; do
    use_kind "$kind"
    run test_chezmoi managed
    for file in .config/rex/init.lua .config/atuin/config.toml .config/fish/conf.d/atuin.fish \
      .config/fish/functions/cw.fish .config/fish/completions/cw.fish .config/fish/functions/git-cleanup-merged.fish; do
      assert_has "$file"
    done
  done
}
