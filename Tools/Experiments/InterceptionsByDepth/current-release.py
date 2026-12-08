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
archived = folder / "released-visibility-counters.json"
assert sha256(archived.read_bytes()).hexdigest() == "7cecd0e83b51f235476556276ed17da4199ea55c1a0cf56f2f94250cf5277c26"
old = read(archived)
current = read(Path(sys.argv[1]))
assert all(row["seeds"] == expected_seeds and row["totals"]["games"] == 1632 for row in (old,current))

reference = json.loads((folder / "nfl-2022-25-depth.json").read_text())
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
print("# Short interceptions on current main")
print()
print("The released visibility fix and current main each cover six regular-season calendars and 1,632 games.")
print("The NFL reference covers the four complete seasons already checked into the audit.")
print()
print("| Air yards | First visibility release, INT / targets | Current main, INT / targets | NFL, INT / targets |")
print("| --- | ---: | ---: | ---: |")
for band in bands:
    print(f"| {band} | {outcomes(old['byDepth'][band])} | {outcomes(current['byDepth'][band])} | {outcomes(nfl[band])} |")

print()
print("| Source | Targets below 10 | Named interceptions below 10 | Charted interceptions with return yards below 10 |")
print("| --- | ---: | ---: | ---: |")
for label, rows in (("First visibility release",old["byDepth"]),("Current main",current["byDepth"]),("NFL",nfl)):
    returns = share(rows,"interceptionsWithReturnYards") if label != "NFL" else "n/a"
    print(f"| {label} | {share(rows,'attempts')} | {share(rows,'interceptions')} | {returns} |")
for label, data in (("First visibility release",old),("Current main",current)):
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
print("| Throw type below 10 air yards | First visibility release, INT / targets | Current main, INT / targets | Current share of short targets |")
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
print(f"Released visibility engine {tag}468f0079eb76da5455591f86e7db8f973c69c525{tag}. Current main {tag}26b041c2f26ea7e7faf2d0eb7f3713ee159b0535{tag}.")
print(f"The released visibility counters came from artifact 16024504184 with SHA-256 {tag}9a268f2e8f2f66e24f9c1451f91cf5cbff53ac6ae1f1c3a5ede8c67de758d9cc{tag}.")
