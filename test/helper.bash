REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

test_chezmoi() {
  chezmoi --source "$REPO" --destination "$BATS_TEST_TMPDIR/home" \
    --config "$BATS_TEST_TMPDIR/chezmoi.yaml" --cache "$BATS_TEST_TMPDIR/cache" \
    --persistent-state "$BATS_TEST_TMPDIR/state.boltdb" --no-tty "$@" </dev/null
}

# Print the data `chezmoi init` writes for these answers, e.g. "work=true,personal=false,headless=false".
init_data() {
  local answers=()
  [ -z "$1" ] || answers=(--promptBool "$1")
  mkdir -p "$BATS_TEST_TMPDIR/home"
  rm -f "$BATS_TEST_TMPDIR/chezmoi.yaml"
  DOTFILES_HOSTNAME="${DOTFILES_HOSTNAME-test-mac}" \
    test_chezmoi init ${answers[@]+"${answers[@]}"} || return
  cat "$BATS_TEST_TMPDIR/chezmoi.yaml"
}

use_kind() {
  local work=false personal=false
  case "$1" in
    work) work=true ;;
    personal) personal=true ;;
    *) echo "unknown kind: $1" >&2; return 2 ;;
  esac
  DOTFILES_TEST=1 init_data "work=$work,personal=$personal,headless=false" >/dev/null
}

# Print a deployed file, given its path relative to the home folder, as a work or personal Mac gets it.
render() {
  use_kind "$1" && test_chezmoi cat "$BATS_TEST_TMPDIR/home/$2"
}

# macOS's bash 3.2 ignores a failing `[[ ]]` that isn't the last line of a test, so use these.
assert_ok() {
  [ "$status" -eq 0 ] || { echo "exit $status: $output"; return 1; }
}

assert_fails() {
  [ "$status" -ne 0 ] || { echo "expected a failure, got: $output"; return 1; }
}

assert_has() {
  local text
  for text in "$@"; do
    case "$output" in
      *"$text"*) ;;
      *) echo "missing: $text"; echo "in: $output"; return 1 ;;
    esac
  done
}

assert_lacks() {
  local text
  for text in "$@"; do
    case "$output" in
      *"$text"*) echo "unexpected: $text"; echo "in: $output"; return 1 ;;
    esac
  done
}
