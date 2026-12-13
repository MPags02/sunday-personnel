import json
import statistics
import sys
from pathlib import Path


def load(root, name):
    return json.loads((root / name).read_text())


root = Path(sys.argv[1])
print("| Career seasons | Retirees | Vault MiB, inline → indexed | Open change | Retained change | Peak change | Twelve lookups | Full scan |")
print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
for age in (2, 30):
    stage = load(root, f"{age}-stage.json")
    assert stage["seasons"] == age and stage["groups"] > 0
    changes = {key: [] for key in ("openSeconds", "retained", "peak", "lookupSeconds", "scanSeconds")}
    for pair in range(1, 7):
        base, review = (load(root, f"{age}-{arm}-{pair}.json") for arm in ("inline", "indexed"))
        assert (base["arm"], review["arm"]) == ("inline", "indexed")
        assert base["retireeCount"] == review["retireeCount"] == stage["retirees"]
        for key in ("metadataSignature", "lookupSignature", "scanSignature"):
            assert base[key] == review[key], (age, pair, key)
        changes["retained"].append((review["retained"] - review["before"]) - (base["retained"] - base["before"]))
        for key in changes.keys() - {"retained"}:
            changes[key].append(review[key] - base[key])
    mib = 2**20
    sizes = f'{stage["originalVaultBytes"]/mib:.2f} → {stage["indexedVaultBytes"]/mib:.2f}'
    cells = []
    for key, values in changes.items():
        scale, unit = (1/mib, "MiB") if key in ("retained", "peak") else (1000, "ms")
        win = sum(value < 0 for value in values)
        cells.append(f"{statistics.median(values)*scale:+.2f} {unit} ({win}/6 lower)")
    print(f'| {age} | {stage["retirees"]:,} | {sizes} | ' + " | ".join(cells) + " |")
print()
print("Each measured open reads and decompresses the whole saved vault, then decodes only the retired-player field.")
print("The indexed arm also verifies each compressed profile group. Other vault fields and every original profile matched during staging.")
