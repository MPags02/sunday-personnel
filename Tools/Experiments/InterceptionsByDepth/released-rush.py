"""Reconcile the released short-pick mix and separate targets from risk by depth."""
from hashlib import sha256
from pathlib import Path
import json
import sys

from compare import read

bands = ("behind line", "0-9", "10-19", "20+")
short = bands[:2]
expected_seeds = [30601, 30602, 30603, 30611, 30612, 30613]
folder = Path(__file__).parent
before_path, after_path = map(Path, sys.argv[1:])
before_calendars = json.loads(before_path.read_bytes())
after_calendars = json.loads(after_path.read_bytes())

def alignment(calendars):
    result = []
    for calendar in calendars:
        assert len(calendar["fixtureOrder"]) == 272
        assert len({fixture[0] for fixture in calendar["fixtureOrder"]}) == 272
        assert len(calendar["rosterOrder"]) == 32
        result.append((calendar["seed"], calendar["fixtureOrder"], calendar["rosterOrder"]))
    return result

assert alignment(before_calendars) == alignment(after_calendars), "Fixtures or opening rosters differ"
old = read(before_path)
current = read(after_path)
assert all(row["seeds"] == expected_seeds and row["totals"]["games"] == 1632 for row in (old, current))
reference_path = folder / "nfl-2022-25-depth.json"
assert sha256(reference_path.read_bytes()).hexdigest() == "7a8cb74d5d66eafa83f81ddaee9de53b5fb2dd7aa29a8ded75cc7fd0c4df7ca4"

reference = json.loads(reference_path.read_bytes())
assert [row["year"] for row in reference["seasons"]] == [2022, 2023, 2024, 2025]
nfl = {}
for band in bands:
    record = reference["byDepth"][band]
    for key in ("targets", "interceptions"):
        assert record[key] == sum(row["byDepth"][band][key] for row in reference["seasons"])
    nfl[band] = {"attempts": record["targets"], "interceptions": record["interceptions"]}
assert all(set(view) == set(bands) for view in (old["byDepth"], current["byDepth"], nfl))


def percentage(value, total):
    return f"{100 * value / total:.2f}%" if total else "n/a"


def share(rows, field):
    return percentage(sum(rows[band][field] for band in short), sum(rows[band][field] for band in bands))


def short_pick_share(throws, risk):
    expected = {band: throws[band]["attempts"] * risk[band]["interceptions"] / risk[band]["attempts"]
                for band in bands}
    return percentage(sum(expected[band] for band in short), sum(expected.values()))


def outcomes(row):
    count = row["interceptions"]
    attempts = row["attempts"]
    assert 0 <= count <= attempts
    return f"{count:,} / {attempts:,} ({percentage(count, attempts)})"


tag = chr(96)
print("# Interception depth before and after the released rush update")
print()
print("Both releases cover the same six opening-roster calendars and 1,632 regular-season games.")
print("The NFL reference covers the four complete seasons already checked into the audit.")
print()
print("| Release | Official attempts | Official picks | Picks per game |")
print("| --- | ---: | ---: | ---: |")
for label, data in (("Before #572", old), ("After #572", current)):
    totals = data["totals"]
    per_game = totals["officialInterceptions"] / totals["games"]
    print(f"| {label} | {totals['officialAttempts']:,} | {totals['officialInterceptions']:,} | {per_game:.3f} |")
print()
print("| Air yards | Before #572, INT / targets | After #572, INT / targets | NFL, INT / targets |")
print("| --- | ---: | ---: | ---: |")
for band in bands:
    print(f"| {band} | {outcomes(old['byDepth'][band])} | {outcomes(current['byDepth'][band])} | {outcomes(nfl[band])} |")

print()
print("| Source | Targets below 10 | Named interceptions below 10 | Charted interceptions with return yards below 10 |")
print("| --- | ---: | ---: | ---: |")
for label, rows in (("Before #572",old["byDepth"]),("After #572",current["byDepth"]),("NFL",nfl)):
    returns = share(rows,"interceptionsWithReturnYards") if label != "NFL" else "n/a"
    print(f"| {label} | {share(rows,'attempts')} | {share(rows,'interceptions')} | {returns} |")
for label, data in (("Before #572",old),("After #572",current)):
    unseen = sum(data["byDepth"][band]["unseenUnchartedMarkerInterceptions"] for band in short)
    totals = data["totals"]
    missing = totals["interceptionsWithoutNamedTargetAndDepth"]
    print()
    print(f"{label} recorded {unseen:,} unseen uncharted short marker interceptions and {missing:,} official "
          f"interceptions without both a charted depth and a named target.")

now = current["byDepth"]
print()
print("| Counterfactual for short share of named picks | Share |")
print("| --- | ---: |")
for label, throws, risk in (("Current target mix and NFL risk",now,nfl),
                            ("NFL target mix and current risk",nfl,now)):
    print(f"| {label} | {short_pick_share(throws,risk)} |")

print()
print("| Throw type below 10 air yards | Before #572, INT / targets | After #572, INT / targets | Current share of short targets |")
print("| --- | ---: | ---: | ---: |")
old_read, new_read = (data["byDepthAndRead"] for data in (old,current))
reads = sorted({key for rows in (old_read,new_read) for band in short for key in rows[band]})
all_short_targets = sum(now[band]["attempts"] for band in short)
for name in reads:
    prior, fresh = (dict((key, sum(arm[band].get(name,{}).get(key,0) for band in short))
                        for key in ("attempts","interceptions")) for arm in (old_read,new_read))
    print(f"| {name} | {outcomes(prior)} | {outcomes(fresh)} | {percentage(fresh['attempts'],all_short_targets)} |")
print()
print("The two rate substitutions are descriptive comparisons. Read groups describe engine charting and can differ in coverage and field position.")
print()
print(f"Before {tag}7b2b0ee4ea22811c3aadb30e58bcb6fee36d6c6e{tag}. After {tag}88a531fe2d02884e783fdb666591e8027f261b65{tag}.")
