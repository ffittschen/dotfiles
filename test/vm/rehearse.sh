#!/usr/bin/env bash
# Rehearses the setup of a new Mac in a VirtualBuddy VM.
#   test/vm/rehearse.sh prepare        make the folder to share with the VM once (key and script)
#   test/vm/rehearse.sh work|personal  reset the VM and run the whole setup in it
# Set DOTFILES_VM_USER if the account in the VM isn't called like yours.

set -euo pipefail

# Only this VM is ever stopped or reset. It's created from the base image with:
#   vbctl create "Dotfiles Rehearsal" --base "Dotfiles Base"
vm="Dotfiles Rehearsal"
user="${DOTFILES_VM_USER:-$USER}"
port=52222

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cache="$repo/test/.cache"
key="$cache/id_ed25519"
vbctl="/Applications/VirtualBuddy.app/Contents/MacOS/vbctl"
kind="${1:-}"

step() { printf '\n==> %s\n' "$*"; }
fail() {
  printf '\nFAILED: %s\n' "$*" >&2
  exit 1
}

case "$kind" in
  prepare)
    mkdir -p "$cache/guest"
    [ -f "$key" ] || ssh-keygen -q -t ed25519 -N '' -C "dotfiles rehearsal VM only" -f "$key"
    cp "$key.pub" "$repo/test/vm/prepare-guest.sh" "$cache/guest/"
    echo "Share this folder with the VM, and run prepare-guest.sh in it: $cache/guest"
    exit 0
    ;;
  work | personal) ;;
  *) fail "usage: test/vm/rehearse.sh prepare|work|personal" ;;
esac
[ -f "$key" ] || fail "There's no key yet. Run: test/vm/rehearse.sh prepare"

guest() {
  /usr/bin/ssh -F /dev/null -i "$key" -p "$port" -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes \
    -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$cache/known_hosts" -o ConnectTimeout=5 \
    -o ServerAliveInterval=30 -o LogLevel=ERROR "$user@127.0.0.1" "$@"
}

# Run a bash script from stdin in the VM. Its login shell turns into fish during the setup.
guest_bash() { guest /bin/bash -s; }

log="$cache/rehearsal-$kind.log"
exec > >(tee "$log") 2>&1

step "Resetting $vm"
"$vbctl" stop "$vm" --force --wait --quiet || [ $? -eq 5 ]
"$vbctl" reset "$vm" --quiet
"$vbctl" start "$vm" --wait-for-guest --quiet --timeout 300

step "Opening the tunnel. Approve it in VirtualBuddy if it asks."
case "$("$vbctl" tunnel list "$vm")" in
  *"$port"*) ;;
  *) "$vbctl" tunnel add "$vm" "host:$port" guest:22 --wait --timeout 300 ;;
esac
tries=0
until guest true 2>/dev/null; do
  tries=$((tries + 1))
  [ "$tries" -lt 60 ] || fail "The VM can't be reached over SSH."
  sleep 5
done
[ "$(guest sysctl -n kern.hv_vmm_present)" = 1 ] || fail "Port $port doesn't lead to a virtual machine."

step "Copying the working tree"
# Everything git would track, so that unpushed changes are tested and the caches stay here.
git -C "$repo" ls-files -co --exclude-standard -z |
  COPYFILE_DISABLE=1 tar -C "$repo" --null -T - -cf - |
  guest 'mkdir -p ~/.local/share/chezmoi && tar -xf - -C ~/.local/share/chezmoi'

bootstrap() { guest "/usr/bin/env DOTFILES_TEST=1 .local/share/chezmoi/bootstrap.sh $kind" </dev/null; }

step "First run"
time bootstrap || fail "The first run failed."

step "Checking for differences"
guest /usr/bin/env DOTFILES_TEST=1 .config/mise/tasks/dotfiles/check || fail "dotfiles:check found differences."

# Everything a second run could change.
state() {
  guest_bash <<'GUEST'
PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:/opt/homebrew/bin:$PATH"
cd ~
chezmoi managed --include=files --path-style=absolute | while read -r file; do shasum -a 256 "$file"; done
brew list --versions
mise ls --installed
dockutil --list | cut -f 1,3
for domain in NSGlobalDomain com.apple.finder com.apple.Safari com.apple.universalaccess; do
  defaults read "$domain" | grep -v -i -e stamp -e mod-count | sed "s/^/$domain /"
done
dscl . -read "/Users/$USER" UserShell
GUEST
}

step "Second run"
state >"$cache/before"
bootstrap >"$cache/second-run" 2>&1 || { cat "$cache/second-run"; fail "The second run failed."; }
cat "$cache/second-run"
state >"$cache/after"
diff "$cache/before" "$cache/after" || fail "The second run changed something."
if grep -E '==> Installing (Homebrew|mise|Claude Code)|Registering Claude plugin' "$cache/second-run"; then
  fail "The second run repeated an installation."
fi

step "Starting each shell"
for shell in /bin/bash /bin/zsh /opt/homebrew/bin/fish; do
  output="$(guest -tt "/usr/bin/env TERM=xterm-256color $shell -lic 'exit 0'" 2>&1 </dev/null)" || fail "$shell exited with an error: $output"
  if grep -iE 'error|not found|unknown|warn|no such' <<<"$output"; then fail "$shell printed an error."; fi
  echo "$shell starts cleanly"
done

step "Trying a wrong mise checksum"
guest_bash <<'GUEST'
set -e
mv ~/.local/bin/mise ~/mise-aside
sed -i '' 's/^mise_installer_sha256=.*/mise_installer_sha256="0000000000000000000000000000000000000000000000000000000000000000"/' ~/.local/share/chezmoi/bootstrap.sh
GUEST
if bootstrap; then fail "A wrong checksum didn't stop the run."; fi
if guest test -e .local/bin/mise; then fail "mise was installed despite the wrong checksum."; fi

step "PASSED as a $kind Mac. Log: $log"
