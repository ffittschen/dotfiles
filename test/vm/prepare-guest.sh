#!/usr/bin/env bash
# Runs once inside a fresh macOS VM, before it becomes the base image for the rehearsals.
# Expects the public key id_ed25519.pub next to it. `rehearse.sh prepare` puts both into one folder.

set -euo pipefail

if [ "$(sysctl -n kern.hv_vmm_present)" != 1 ]; then
  echo "This script only runs inside a virtual machine: it allows sudo without a password." >&2
  exit 1
fi

folder="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Allowing the test key to sign in"
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys"
grep -qxF "$(cat "$folder/id_ed25519.pub")" "$HOME/.ssh/authorized_keys" ||
  cat "$folder/id_ed25519.pub" >>"$HOME/.ssh/authorized_keys"
chmod 600 "$HOME/.ssh/authorized_keys"

echo "==> Allowing sudo without a password (asks for it one last time)"
rule="$(mktemp)"
echo "$USER ALL=(ALL) NOPASSWD: ALL" >"$rule"
sudo visudo -cf "$rule" >/dev/null
sudo install -m 440 -o root -g wheel "$rule" /etc/sudoers.d/dotfiles-rehearsal
rm "$rule"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "==> Installing the command line tools (takes a few minutes)"
  # softwareupdate only offers them while this file exists.
  marker=/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
  touch "$marker"
  label="$(softwareupdate --list 2>/dev/null | sed -n 's/^\* Label: \(Command Line Tools.*\)$/\1/p' | sort -V | tail -n 1)"
  [ -n "$label" ] || { echo "softwareupdate doesn't offer the command line tools." >&2; exit 1; }
  sudo softwareupdate --install "$label"
  rm -f "$marker"
fi
xcode-select -p >/dev/null

echo "==> Checking Remote Login"
nc -z 127.0.0.1 22 || {
  echo "Turn on Remote Login, with full disk access, in System Settings > General > Sharing. Then run this again." >&2
  exit 1
}

echo "Done. The user name for the rehearsal is $USER. Shut the VM down now."
