# Always-on server on Azure (alerts on iPhone or any phone)

Run Rewards_Watcher on a tiny Azure VM so it checks the Rewards store 24/7,
whether or not your phone or computer is on. Alerts reach you through **ntfy**
(push) and **email**. It uses the Python watcher in **lite mode**: plain web
requests, no browser, standard library only.

```
 Azure VM (always on)                             your phone (any, incl. iPhone)
   every 4 min: Rewards store ──► restock? ──►  ntfy push  ─────────► 🚨 banner
                                              └► email ────────────► inbox
   once a day: quiet "I'm alive" push ───────►  ntfy
```

## What it costs: read this first

A VM is billed by the hour, and **the region decides the price**. Check before you
create anything. Azure's public price list can be incomplete for newer regions, so
confirm with `az vm list-skus` and, after a day, *Cost Management*:

```bash
python3 deploy/azure/prices.py                       # India regions
python3 deploy/azure/prices.py centralindia westeurope
```

Prices on 3 Dec 2026 (Azure's public price list, USD per month, re-check them):

| Region | Cheapest suitable VM | Notes |
|---|---|---|
| **centralindia** (Pune) ⭐ | **B2ats_v2 ≈ $4** (1 GB RAM), also B1ls $4, B1s $8 | Small burstable VMs exist here |
| southindia (Chennai) | B1s ≈ $11 | |
| **indiasouthcentral** (Hyderabad) | B2ats_v2 is available (a student subscription runs one there) | Azure's public price list shows no B-series prices for this region, so the cost can't be checked in advance. Compare *Cost Management* after a day |

Per month on top of the VM: 30 GB Standard HDD disk ≈ $1.7, Standard static
public IP ≈ $3.7. So **Central India ≈ $9.4/month**, and ≈ **$5.4/month** if
the VM itself is covered by the free allowance below.

**Azure for Students** gives $100 of credit for 12 months (no credit card),
and its 12-month free amounts include 750 hours a month of B1s, B2pts v2 and
B2ats v2 VMs: enough for one VM running all month. The allowance is for new
Azure customers, so check **Cost Management** in the portal after a day to
see whether the VM line is $0. Set a **budget alert** there too.

> Student subscriptions can restrict which regions you may create resources
> in. `create-vm.sh` checks that the size is offered and allowed in your
> region before creating anything.

## Set it up

You need: the Azure CLI (`brew install azure-cli` on macOS), an Azure
subscription, and this repo cloned on your computer with a working
`config.json` and `session.json` (see "From scratch" below).

```bash
az login                                  # sign in with the account that owns the subscription
./deploy/azure/create-vm.sh               # creates the VM (asks before spending anything)
./deploy/azure/finish-setup.sh azureuser@<the-ip-it-printed>
```

`create-vm.sh` creates one resource group (`rewards-watcher-rg`) with one VM,
a 30 GB Standard HDD disk and a public IP. On first boot, the VM installs
Python and git, clones this repo and sets its timezone to India (`cloud-init.yaml`).
`finish-setup.sh` copies your settings and sign-in to it (private, `chmod 600`),
installs the **systemd service** and sends a test alert.

Change the defaults with environment variables, for example
`LOCATION=southindia SIZE=Standard_B1s ./deploy/azure/create-vm.sh`.
### Already have an Azure VM? Use it (no new VM, no extra credit)

If you already run a Linux VM, add the watcher to it as a separate service. This
leaves whatever runs there untouched, and needs no SSH key to start, because it
goes through Azure's "run command":

```bash
az login
./deploy/azure/use-existing-vm.sh <resource-group> <vm-name>
./deploy/azure/finish-setup.sh rewardswatcher@<the-ip-it-printed>
```

`provision-vm.sh` (run on the VM by the first script) creates a separate
unprivileged user **`rewardswatcher`** with its own folder, installs the
service, adds an SSH key for that user only, and lets it restart just its own
service. Nothing about your other user accounts or services changes, and the
VM's clock and timezone stay as they are.

> If `az login --use-device-code` is blocked ("security defaults"), use plain
> `az login --tenant <tenant-id>`, which opens a browser window instead.

## Alerts on an iPhone

1. Install **ntfy** from the App Store, tap **+**, enter your topic (the one in
   `config.json` under `ntfy.topic`), keep the server `ntfy.sh`, **Subscribe**.
2. Allow notifications. If you use Focus modes, allow ntfy in them, or restock
   alerts will be silenced.
3. Add your email in `setup` as the backup channel.

**If your phone is offline** when a card restocks: ntfy.sh holds the message
for about 12 hours and delivers it as soon as the phone reconnects. Email waits
in your inbox for as long as it takes. (A restock usually sells out in minutes,
so a late alert is mainly useful to know it happened.)

**Alerts are retried** (3 attempts) if ntfy or your mail server has a hiccup.

## How it stays alive

- **systemd** starts it on boot and restarts it 30 seconds after any crash, with
  no limit on restarts.
- **Microsoft's store returns a 503 error now and then** (about 5% of checks, from any
  network). A failed check is retried after 20 s and again after 60 s before it
  counts as failed, so a single hiccup no longer leaves a 4-minute blind spot.
- After **6 failed checks in a row** (about 25 min) you get one calm alert, *"Rewards store
  is having trouble"*, saying whether it's Microsoft's errors or the server's
  connection, and a *"Rewards store is back"* push when it clears. Tune with
  `"retry_seconds": [20, 60]` and `"trouble_after_failures": 6` in `config.json`.
- **Daily "alive" push** at 09:00 (India time, quiet): *"N checks OK, M failed,
  last: 2 cards, 0 in stock"*. If it stops arriving, check the VM. Turn it off or
  change the time with `"heartbeat": {"enabled": true, "hour": 9, "timezone": "Asia/Kolkata"}` in `config.json`
  (it uses its own timezone setting, so the VM's clock doesn't matter).
- Ubuntu installs security updates automatically.

## Day-2: what you do, and when

`<user>` is `azureuser` for a VM made by `create-vm.sh`, or `rewardswatcher` when you
used an existing VM.

| Situation | What to do |
|---|---|
| "Rewards_Watcher signed out" alert | Your Microsoft sign-in expired. On a computer with the full install run `.venv/bin/python rewards_watcher.py login`, then `./deploy/push-session.sh <user>@<ip>`. The VM picks it up on its next check |
| Is it running? | `ssh -i ~/.ssh/rewards_azure_ed25519 <user>@<ip> 'sudo systemctl status rewards-watcher --no-pager'` |
| Live log | `... 'journalctl -u rewards-watcher -f'` |
| Restock history | `... 'cd Rewards_Watcher && .venv/bin/python rewards_watcher.py history'` |
| Update the watcher | `... 'cd Rewards_Watcher && git pull && sudo systemctl restart rewards-watcher'` |
| Change settings | Edit `config.json` on the VM (or here, then run `finish-setup.sh` again), then `sudo systemctl restart rewards-watcher` |
| Forgot the VM's IP | `az vm show -d -g rewards-watcher-rg -n rewards-watcher --query publicIps -o tsv` |
| **Stop all costs** | `az group delete --name rewards-watcher-rg` (deletes the VM, disk and IP) |

`push-session.sh` exports your sign-in from a local browser profile; use the
`-i` key option via `KEY=~/.ssh/rewards_azure_ed25519` if it can't find the key.

## From scratch (if you lost your local folder)

Nothing important lives only on your computer except two private files that
git deliberately doesn't hold: `config.json` (settings, your ntfy topic and mail
password) and `session.json` (your Microsoft sign-in). Both can be recreated:

```bash
git clone https://github.com/Mohammed-Shajith/Rewards_Watcher.git
cd Rewards_Watcher
./setup.sh                                                  # installs, asks for ntfy topic + email
.venv/bin/python rewards_watcher.py login                   # sign in to Rewards once
python3 deploy/azure/prices.py                              # (optional) re-check prices
./deploy/azure/create-vm.sh && ./deploy/azure/finish-setup.sh azureuser@<ip>
```

If the VM is still running, skip `create-vm.sh`. Run `finish-setup.sh` against
it to replace its settings and sign-in. Your existing ntfy topic can be reused
(copy it from the VM's `config.json`) so your phone stays subscribed.

## Security notes

- The VM accepts **SSH keys only** (no password). The key is `~/.ssh/rewards_azure_ed25519`,
  created by `create-vm.sh`. Back it up or you can only reach the VM through the
  Azure portal.
- `session.json` and `config.json` on the VM are owner-only. Whoever has
  `session.json` is signed in to your Rewards account.
- Anyone who knows your ntfy topic can read your alerts. Keep it private.
- The VM runs an automation-like request pattern from an Azure datacenter IP.
  Microsoft may ask you to sign in again more often than from your phone.
