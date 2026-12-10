#!/usr/bin/env bash
# Run once on omarchy, in your own terminal:  bash setup.sh
# Lets Study Buddy LOOK at this computer over Tailscale. Its key can only run
# the look-only reader (~/.local/bin/sb-reader); it cannot run anything else.
set -euo pipefail

READER_URL="https://raw.githubusercontent.com/PeyHunter/k3s-gitOps/main/study-buddy/omarchy/sb-reader"
PUBKEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIcYedTg+670YbL9bE4Fc/KwK/7qu4qogvUkP544+88M study-buddy-sync@k3s-2"
READER="$HOME/.local/bin/sb-reader"

say() { printf '\n==> %s\n' "$*"; }

if [ "$(id -u)" = 0 ]; then
  echo "Please run this as yourself (not with sudo). It will ask for your password when needed."
  exit 1
fi

say "Installing ssh, python, ripgrep and grim (may ask for your password)..."
sudo pacman -S --needed --noconfirm openssh rsync python ripgrep grim

say "Turning on the ssh server (keys only, no passwords)..."
printf '%s\n' \
  "# Added by Study Buddy setup: key logins only." \
  "PasswordAuthentication no" \
  "KbdInteractiveAuthentication no" \
  | sudo tee /etc/ssh/sshd_config.d/10-study-buddy.conf >/dev/null
sudo ssh-keygen -A >/dev/null   # a fresh install has no host keys yet
sudo sshd -t
sudo systemctl enable --now sshd
sudo systemctl reload sshd

if command -v ufw >/dev/null && sudo ufw status | grep -q "Status: active"; then
  say "Firewall is on: allowing ssh only over Tailscale..."
  sudo ufw allow in on tailscale0 to any port 22 proto tcp
else
  say "Firewall (ufw) is not active, nothing to change there."
fi

say "Downloading the look-only reader..."
mkdir -p "$HOME/.local/bin"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl -fsSL "$READER_URL" -o "$tmp"
if ! head -n1 "$tmp" | grep -q python3; then
  echo "The download does not look like the reader. Stopping, nothing installed."
  exit 1
fi
install -m 755 "$tmp" "$READER"
echo "Installed $READER"

say "Giving Study Buddy's key look-only access..."
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys"
keys_tmp="$(mktemp "$HOME/.ssh/authorized_keys.XXXXXX")"
grep -v -e 'study-buddy-sync@k3s-2' -e 'sb-reader' "$HOME/.ssh/authorized_keys" > "$keys_tmp" || true
echo "restrict,command=\"$READER\" $PUBKEY" >> "$keys_tmp"
chmod 600 "$keys_tmp"
mv "$keys_tmp" "$HOME/.ssh/authorized_keys"

say "Quick self-check..."
if SSH_ORIGINAL_COMMAND='{"op":"ls","path":"~"}' "$READER" | grep -q '"ok": true'; then
  echo "Reader works."
else
  echo "Reader did not answer as expected. Tell Claude what you see above."
  exit 1
fi

echo
echo "Done. Tell Claude: omarchy done"
