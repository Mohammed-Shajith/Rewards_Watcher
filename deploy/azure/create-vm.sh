#!/usr/bin/env bash
# Create one small Azure VM for Rewards_Watcher. On first boot it installs
# the watcher by itself (see cloud-init.yaml). Run on your computer, signed in
# to Azure (az login).
#
#   ./deploy/azure/create-vm.sh                       # defaults below
#   LOCATION=centralindia SIZE=Standard_B2ats_v2 ./deploy/azure/create-vm.sh
#   ./deploy/azure/create-vm.sh -y                    # skip the confirmation
#
# Cost control: smallest practical size, 30 GB Standard HDD (cheapest disk),
# one Standard static public IP. Check prices for YOUR region first: not every
# region has small VMs (see docs/azure-server.md).
set -euo pipefail
cd "$(dirname "$0")/../.."

RG="${RG:-rewards-watcher-rg}"
VM="${VM:-rewards-watcher}"
LOCATION="${LOCATION:-centralindia}"
SIZE="${SIZE:-Standard_B2ats_v2}"
DISK_GB="${DISK_GB:-30}"
ADMIN="${ADMIN:-azureuser}"
REPO_URL="${REPO_URL:-https://github.com/Mohammed-Shajith/Rewards_Watcher.git}"
KEY="${KEY:-$HOME/.ssh/rewards_azure_ed25519}"

command -v az >/dev/null || { echo "Install the Azure CLI first (macOS: brew install azure-cli), then: az login"; exit 1; }
az account show >/dev/null 2>&1 || { echo "Not signed in. Run: az login"; exit 1; }

echo "Subscription : $(az account show --query name -o tsv)"
echo "Resource group: $RG   VM: $VM   Region: $LOCATION   Size: $SIZE   Disk: ${DISK_GB} GB Standard HDD"

# Is this size offered here, and not blocked for this subscription?
SKU_INFO="$(az vm list-skus --location "$LOCATION" --size "$SIZE" --resource-type virtualMachines \
  --query "[0].{name:name, blocked:restrictions[0].reasonCode}" -o tsv 2>/dev/null || true)"
if [ -z "$SKU_INFO" ]; then
  echo "x $SIZE is not offered in $LOCATION. Cheaper sizes may exist elsewhere: see docs/azure-server.md"; exit 1
fi
case "$SKU_INFO" in *NotAvailableForSubscription*|*QuotaId*)
  echo "x $SIZE is blocked for your subscription in $LOCATION. Try another region (az account list-locations -o table)."; exit 1;;
esac

if [ "${1:-}" != "-y" ]; then
  read -r -p "Create it? This uses your Azure credit (see docs/azure-server.md for the cost). [y/N] " ok
  [ "$ok" = "y" ] || { echo "Cancelled, nothing created."; exit 0; }
fi

mkdir -p "$(dirname "$KEY")"
[ -f "$KEY" ] || ssh-keygen -q -t ed25519 -N "" -C "rewards-watcher-azure" -f "$KEY"

CLOUD_INIT="$(mktemp)"
sed -e "s|__ADMIN__|$ADMIN|g" -e "s|__REPO_URL__|$REPO_URL|g" deploy/azure/cloud-init.yaml > "$CLOUD_INIT"

az group create --name "$RG" --location "$LOCATION" -o none
az vm create \
  --resource-group "$RG" --name "$VM" --location "$LOCATION" \
  --image "Canonical:ubuntu-24_04-lts:server:latest" \
  --size "$SIZE" \
  --os-disk-size-gb "$DISK_GB" --storage-sku Standard_LRS \
  --public-ip-sku Standard \
  --admin-username "$ADMIN" --authentication-type ssh --ssh-key-values "$KEY.pub" \
  --custom-data "$CLOUD_INIT" \
  --nsg-rule SSH \
  --output none
rm -f "$CLOUD_INIT"

IP="$(az vm show -d -g "$RG" -n "$VM" --query publicIps -o tsv)"
echo
echo "VM created: $ADMIN@$IP   (SSH key: $KEY)"
echo "It's installing the watcher now (about a minute). Next, from this folder:"
echo "  ./deploy/azure/finish-setup.sh $ADMIN@$IP"
