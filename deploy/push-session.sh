#!/usr/bin/env bash
# Run ON YOUR COMPUTER (where you ran `login`). Copies your sign-in to the
# server over SSH. The running watcher picks it up automatically.
#   ./deploy/push-session.sh user@server [remote-folder]
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -lt 1 ]; then
  echo "Usage: ./deploy/push-session.sh user@server [remote-folder]"
  echo "Example: ./deploy/push-session.sh pi@raspberrypi.local"
  exit 1
fi
HOST="$1"
# Use the Azure VM key if it exists (created by deploy/azure/create-vm.sh); override with KEY=...
KEY="${KEY:-$HOME/.ssh/rewards_azure_ed25519}"
SSH_OPTS=()
[ -f "$KEY" ] && SSH_OPTS=(-i "$KEY" -o IdentitiesOnly=yes)
REMOTE_DIR="${2:-Rewards_Watcher}"

AGENT="gui/$(id -u)/com.rewardswatcher.agent"
paused=false
if [ "$(uname)" = "Darwin" ] && launchctl print "$AGENT" >/dev/null 2>&1; then
  echo "==> Pausing the background watcher on this Mac (it uses the browser profile)"
  ./deploy/macos-agent.sh stop >/dev/null
  paused=true
  sleep 2
fi

echo "==> Refreshing session.json from your browser profile"
.venv/bin/python rewards_watcher.py export-session >/dev/null

if [ "$paused" = true ]; then
  echo "    (leaving the Mac watcher stopped so you don't get alerts twice;"
  echo "     './deploy/macos-agent.sh uninstall' removes it for good)"
fi

echo "==> Copying to $HOST:$REMOTE_DIR/session.json"
scp -q "${SSH_OPTS[@]}" session.json "$HOST:$REMOTE_DIR/session.json"
ssh "${SSH_OPTS[@]}" "$HOST" "chmod 600 '$REMOTE_DIR/session.json'"
echo "Done. The watcher on the server reloads it on its next check."
