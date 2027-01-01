#!/usr/bin/env bash
# Add Rewards_Watcher to an Azure VM you already have (no new VM, no extra
# cost), without touching what runs there. Uses Azure's "run command", so it
# needs no SSH key. Sign in first with `az login`.
#
#   ./deploy/azure/use-existing-vm.sh <resource-group> <vm-name>
#   BRANCH=feature/x ./deploy/azure/use-existing-vm.sh my-rg my-vm
#
# Then: ./deploy/azure/finish-setup.sh rewardswatcher@<ip>
set -euo pipefail
cd "$(dirname "$0")/../.."

[ $# -ge 2 ] || { echo "Usage: ./deploy/azure/use-existing-vm.sh <resource-group> <vm-name>"; exit 1; }
RG="$1"; VM="$2"
KEY="${KEY:-$HOME/.ssh/rewards_azure_ed25519}"
az account show >/dev/null 2>&1 || { echo "Not signed in. Run: az login"; exit 1; }

state="$(az vm show -d -g "$RG" -n "$VM" --query "{os:storageProfile.osDisk.osType, power:powerState}" -o tsv)"
case "$state" in
  Linux*running*) ;;
  *) echo "Expected a running Linux VM, got: $state"; exit 1;;
esac

mkdir -p "$(dirname "$KEY")"
[ -f "$KEY" ] || ssh-keygen -q -t ed25519 -N "" -C "rewards-watcher-azure" -f "$KEY"

echo "==> Provisioning $VM (adds a separate user and service; nothing existing is changed)"
SCRIPT="$(mktemp)"
{ echo "export PUBKEY='$(cat "$KEY.pub")'"; echo "export BRANCH='${BRANCH:-main}'"; cat deploy/azure/provision-vm.sh; } > "$SCRIPT"
az vm run-command invoke -g "$RG" -n "$VM" --command-id RunShellScript \
  --scripts @"$SCRIPT" \
  --query "value[0].message" -o tsv 2>&1 | grep -vE "SyntaxWarning|excludedActions|following actions"
rm -f "$SCRIPT"

IP="$(az vm show -d -g "$RG" -n "$VM" --query publicIps -o tsv)"
echo
echo "Next: ./deploy/azure/finish-setup.sh rewardswatcher@$IP"
