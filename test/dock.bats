setup() {
  load helper
  ROOT="$BATS_TEST_TMPDIR/root"
  PLIST="$BATS_TEST_TMPDIR/dock.plist"
  FAKE_HOME="$BATS_TEST_TMPDIR/dock-home"
  mkdir -p "$FAKE_HOME/Pictures/Screenshots" "$FAKE_HOME/Downloads"
  echo '{"persistent-apps": [], "persistent-others": [], "recent-apps": []}' >"$BATS_TEST_TMPDIR/dock.json"
  plutil -convert xml1 -o "$PLIST" "$BATS_TEST_TMPDIR/dock.json"
  local app
  for app in Safari Rex Mud Zed "Brave Browser" Claude Slack "Microsoft Teams" "Microsoft Outlook" \
    Obsidian 1Password Spotify Tower Xcodes Xcode-27.9.0 Xcode-27.10.0; do
    mkdir -p "$ROOT/Applications/$app.app"
  done
  for app in Mail Messages Calendar Photos "System Settings"; do
    mkdir -p "$ROOT/System/Applications/$app.app"
  done
  for app in Xcode-27.9.0 Xcode-27.10.0; do
    mkdir -p "$ROOT/Applications/$app.app/Contents/Applications/DeviceHub.app"
  done
}

# Run the Dock task for a kind of Mac on the temporary Dock file.
dock() {
  local kind="$1"
  shift
  render "$kind" .config/mise/tasks/dotfiles/dock >"$BATS_TEST_TMPDIR/dock-task"
  HOME="$FAKE_HOME" DOCK_APPS_ROOT="$ROOT" /bin/bash "$BATS_TEST_TMPDIR/dock-task" "$@" "$PLIST"
}

# Print the names in the Dock file, "-" for a small spacer and "|" for the divider.
layout() {
  local section
  for section in persistent-apps persistent-others; do
    plutil -extract "$section" json -o - "$PLIST" |
      jq -r '.[] | if ."tile-type" == "small-spacer-tile" then "-" else ."tile-data"."file-label" end'
    [ "$section" = persistent-others ] || echo "|"
  done | paste -sd, -
}

@test "work: sections and order" {
  dock work
  run layout
  [ "$output" = "Safari,Rex,Mud,Zed,Xcode-27.10.0,DeviceHub,-,Slack,Microsoft Teams,Microsoft Outlook,-,Calendar,Obsidian,-,1Password,Spotify,System Settings,Tower,-,|,Screenshots,Downloads,-" ] || { echo "$output"; return 1; }
}

@test "personal: sections and order" {
  dock personal
  run layout
  [ "$output" = "Safari,Rex,Mud,Brave Browser,Claude,-,Mail,Messages,-,Calendar,Obsidian,Photos,-,1Password,Spotify,System Settings,-,|,Screenshots,Downloads,-" ] || { echo "$output"; return 1; }
}

@test "a rebuild replaces what was there" {
  dock work
  dock personal
  run layout
  assert_lacks Slack Tower
  assert_has "Safari,Rex,Mud,Brave Browser"
}

@test "missing app is skipped" {
  rm -r "$ROOT/Applications/Rex.app"
  dock work
  run layout
  assert_has "Safari,Mud,Zed,"
  assert_lacks Rex
}

@test "newest Xcode wins" {
  dock work
  run plutil -p "$PLIST"
  assert_has "Xcode-27.10.0.app/Contents/Applications/DeviceHub.app"
  assert_lacks 27.9.0 Xcodes.app
}

@test "a finished Xcode wins over its beta, and a newer beta over both" {
  mkdir -p "$ROOT/Applications/Xcode-28.0.0.app" "$ROOT/Applications/Xcode-28.0.0-Beta.6.app" \
    "$ROOT/Applications/Xcode-28.0.0-Release.Candidate.app"
  dock work
  run layout
  assert_has ",Xcode-28.0.0,"
  mkdir "$ROOT/Applications/Xcode-28.1.0-Beta.app"
  dock work
  run layout
  assert_has ",Xcode-28.1.0-Beta,"
}

@test "no Xcode" {
  rm -r "$ROOT/Applications/Xcode-27.9.0.app" "$ROOT/Applications/Xcode-27.10.0.app"
  run dock work
  assert_ok
  run layout
  assert_has "Safari,Rex,Mud,Zed,-,Slack"
}

@test "check finds a change" {
  dock work
  run dock work --check
  assert_ok
  dockutil --remove Safari --no-restart "$PLIST"
  cp "$PLIST" "$BATS_TEST_TMPDIR/before"
  run dock work --check
  [ "$status" -eq 1 ]
  assert_has Safari
  cmp "$PLIST" "$BATS_TEST_TMPDIR/before"
}

@test "check accepts the paths the Dock writes itself" {
  dock work
  plutil -convert xml1 "$PLIST"
  sed -i '' "s|>$ROOT/Applications/Safari.app<|>file:///System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/<|; s|>$ROOT/System/Applications/System Settings.app<|>file://$ROOT/System/Applications/System%20Settings.app/<|" "$PLIST"
  grep -q Cryptexes "$PLIST"
  grep -q 'System%20Settings' "$PLIST"
  run dock work --check
  assert_ok
}

@test "check fails differently when the Dock can't be read" {
  echo broken >"$PLIST"
  run dock work --check
  [ "$status" -eq 2 ]
}
