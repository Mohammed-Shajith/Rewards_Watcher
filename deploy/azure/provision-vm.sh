#!/bin/sh
# Runs ON an Ubuntu/Debian VM, as root (use-existing-vm.sh sends it through
# `az vm run-command`, or run it with sudo). Safe to run again.
#
# Adds Rewards_Watcher to a VM that may already run something else, without
# touching it:
#   - a separate unprivileged user "rewardswatcher" (own home, own files)
#   - the repo and a Python venv in its home (lite mode: standard library only)
#   - a systemd service that starts on boot and restarts after crashes
#   - an SSH key for that user only, and permission to restart only its own service
#
# Settings (environment variables): PUBKEY (required), BRANCH (default main),
# REPO_URL (default the upstream repo).
set -eu   # plain POSIX: Azure run-command uses sh, not bash

U=rewardswatcher
HOME_DIR=/home/$U
DIR=$HOME_DIR/Rewards_Watcher
BRANCH="${BRANCH:-main}"
REPO_URL="${REPO_URL:-https://github.com/Mohammed-Shajith/Rewards_Watcher.git}"
[ -n "${PUBKEY:-}" ] || { echo "PUBKEY (an SSH public key) is required"; exit 1; }

command -v git >/dev/null && command -v python3 >/dev/null || {
  apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git python3 python3-venv; }
python3 -c "import venv, ensurepip" 2>/dev/null || {
  apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3-venv; }

id "$U" >/dev/null 2>&1 || useradd --create-home --shell /bin/bash "$U"
usermod -aG systemd-journal "$U"   # lets the user read its own service log

install -d -m 700 -o "$U" -g "$U" "$HOME_DIR/.ssh"
grep -qxF "$PUBKEY" "$HOME_DIR/.ssh/authorized_keys" 2>/dev/null || echo "$PUBKEY" >> "$HOME_DIR/.ssh/authorized_keys"
chown "$U:$U" "$HOME_DIR/.ssh/authorized_keys"; chmod 600 "$HOME_DIR/.ssh/authorized_keys"

if [ -d "$DIR/.git" ]; then
  sudo -u "$U" git -C "$DIR" fetch -q origin "$BRANCH"
  sudo -u "$U" git -C "$DIR" checkout -q "$BRANCH"
  sudo -u "$U" git -C "$DIR" pull -q --ff-only origin "$BRANCH"
else
  sudo -u "$U" git clone -q -b "$BRANCH" "$REPO_URL" "$DIR"
fi
[ -x "$DIR/.venv/bin/python" ] || sudo -u "$U" python3 -m venv "$DIR/.venv"

sed -e "s|__USER__|$U|g" -e "s|__DIR__|$DIR|g" "$DIR/deploy/rewards-watcher.service" \
  > /etc/systemd/system/rewards-watcher.service
systemctl daemon-reload
systemctl enable rewards-watcher >/dev/null 2>&1   # starts once config.json and session.json arrive

# The user may only manage its own service, nothing else.
cat > /etc/sudoers.d/rewardswatcher <<EOF
$U ALL=(root) NOPASSWD: /usr/bin/systemctl restart rewards-watcher, /usr/bin/systemctl start rewards-watcher, /usr/bin/systemctl stop rewards-watcher, /usr/bin/systemctl status rewards-watcher, /usr/bin/systemctl status rewards-watcher --no-pager
EOF
chmod 440 /etc/sudoers.d/rewardswatcher
visudo -cf /etc/sudoers.d/rewardswatcher >/dev/null || { rm -f /etc/sudoers.d/rewardswatcher; echo "sudoers check failed"; exit 1; }

touch /var/lib/rewards-watcher-ready
echo "provisioned: user=$U dir=$DIR branch=$BRANCH commit=$(sudo -u "$U" git -C "$DIR" rev-parse --short HEAD)"
