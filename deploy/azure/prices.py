#!/usr/bin/env python3
"""Compare Azure VM prices for Rewards_Watcher before you create anything.
Uses Azure's public price list (no sign-in, standard library only).

    python3 deploy/azure/prices.py                      # a few India regions
    python3 deploy/azure/prices.py centralindia westeurope
"""
import json
import sys
import urllib.parse
import urllib.request

API = "https://prices.azure.com/api/retail/prices?currencyCode=USD&$filter="
HOURS = 730  # hours in a month


def query(flt):
    url, out = API + urllib.parse.quote(flt), []
    while url:
        data = json.load(urllib.request.urlopen(url, timeout=30))
        out += data["Items"]
        url = data.get("NextPageLink")
    return out


def vm_prices(region):
    best = {}
    for r in query(f"armRegionName eq '{region}' and serviceName eq 'Virtual Machines' "
                   "and priceType eq 'Consumption'"):
        if ("Windows" in r["productName"] or "Spot" in r["skuName"]
                or "Low Priority" in r["skuName"] or r["retailPrice"] <= 0
                or not r["armSkuName"].startswith("Standard_")):
            continue
        best[r["armSkuName"]] = min(best.get(r["armSkuName"], 1e9), r["retailPrice"])
    return best


def main():
    regions = sys.argv[1:] or ["indiasouthcentral", "centralindia", "southindia", "westindia"]
    print("Linux VM, pay-as-you-go, per month (before any free allowance or student credit)\n")
    for region in regions:
        best = vm_prices(region)
        if not best:
            print(f"{region}: no prices found (wrong name? try: az account list-locations -o table)")
            continue
        small = {n: p for n, p in best.items() if n.startswith("Standard_B")}
        line = ", ".join(f"{n[9:]} ${p * HOURS:.0f}" for n, p in
                         sorted(small.items(), key=lambda kv: kv[1])[:4])
        cheapest = ", ".join(f"{n[9:]} ${p * HOURS:.0f}" for n, p in
                             sorted(best.items(), key=lambda kv: kv[1])[:3])
        print(f"{region:<18} burstable B-series: {line or 'none listed (the public list can be incomplete: check az vm list-skus)'}")
        print(f"{'':<18} cheapest of all sizes: {cheapest}")
    print("\nAlso per month, in most regions: 30 GB Standard HDD disk ~$1.7, "
          "Standard static public IP ~$3.7.")


if __name__ == "__main__":
    main()
