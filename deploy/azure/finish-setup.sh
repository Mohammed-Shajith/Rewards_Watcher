#!/usr/bin/env bash
# Run on your computer after create-vm.sh (or against any Ubuntu VM that already
# has the repo cloned in ~/Rewards_Watcher with a .venv). Copies your settings
# and sign-in to the VM, installs the always-on service and sends a test alert.
#   ./deploy/azure/finish-setup.sh azureuser@<ip>
set -euo pipefail
cd "$(dirname "$0")/../.."

[ $# -ge 1 ] || { echo "Usage: ./deploy/azure/finish-setup.sh azureuser@<ip>"; exit 1; }
HOST="$1"
KEY="${KEY:-$HOME/.ssh/rewards_azure_ed25519}"
SSH=(ssh -i "$KEY" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new "$HOST")
SCP=(scp -q -i "$KEY" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new)

[ -f config.json ] || { echo "No config.json here. Run: .venv/bin/python rewards_watcher.py setup"; exit 1; }
[ -f session.json ] || { echo "No session.json here. Run: .venv/bin/python rewards_watcher.py login"; exit 1; }

echo "==> Waiting for the VM to finish its first-boot setup"
for i in $(seq 1 40); do
  "${SSH[@]}" 'test -f /var/lib/rewards-watcher-ready' 2>/dev/null && break
  [ "$i" = 40 ] && { echo "The VM isn't ready yet. Wait a minute and run this again."; exit 1; }
  sleep 6
done

echo "==> Copying settings and sign-in (private, chmod 600)"
"${SCP[@]}" config.json session.json "$HOST:Rewards_Watcher/"
"${SSH[@]}" 'cd Rewards_Watcher && chmod 600 config.json session.json && python3 - <<EOF
import json
c = json.load(open("config.json"))
c["mac_notifications"] = False
c["fetcher"] = "lite"
c["auth"] = "session"
json.dump(c, open("config.json", "w"), indent=2, ensure_ascii=False)
EOF'

echo "==> Starting the always-on service"
"${SSH[@]}" 'cd Rewards_Watcher && if systemctl cat rewards-watcher >/dev/null 2>&1; then sudo systemctl restart rewards-watcher; else ./deploy/install-service.sh; fi'

echo "==> Sending a test alert"
"${SSH[@]}" 'cd Rewards_Watcher && .venv/bin/python rewards_watcher.py test-alert'

echo
echo "Done. The watcher now runs on the VM, starts on boot and restarts after a crash."
echo "You can close this computer. Status any time:"
echo "  ssh -i $KEY $HOST 'sudo systemctl status rewards-watcher --no-pager'"
