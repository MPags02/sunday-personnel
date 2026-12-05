import collections, io, json, subprocess, sys, zipfile
repo = "repos/MPags02/sunday-personnel"
run = 47468105403
artifacts = json.loads(subprocess.check_output(["gh", "api", f"{repo}/actions/runs/{run}/artifacts"]))["artifacts"]
def load(artifact):
    archive = subprocess.check_output(["gh", "api", f"{repo}/actions/artifacts/{artifact['id']}/zip"])
    with zipfile.ZipFile(io.BytesIO(archive)) as file:
        return [json.loads(line) for line in file.read(file.namelist()[0]).splitlines()]
def pct(n, d):
    return f"{100 * n / d:.2f}%" if d else "—"
def stats(rows):
    reports = [row["report"] for row in rows]
    totals = collections.Counter()
    finishing_play = collections.Counter()
    for report in reports:
        totals.update({key:value for key,value in report.items() if isinstance(value, int)})
        finishing_play.update(report["touchdownPlays"])
    return totals, finishing_play
def print_drives(rows):
    t, finishes = stats(rows)
    drives = t["reachedRedZone"]
    print(f"{t['games']} games, {drives} red-zone visits ({pct(drives,t['possessions'])} of drives), "
          f"{pct(t['redZoneTouchdowns'],drives)} TD on entry, {pct(t['touchdownsAfterRedZoneSnap'],t['snappedInRedZone'])} TD on snap")
    print("TD per red-zone visit by finishing play", {k:pct(v,drives) for k,v in sorted(finishes.items())})
    print("all offensive TD per drive", pct(t["offensiveTouchdowns"],t["possessions"]))
def group_passing(rows, band):
    totals=collections.Counter()
    for row in rows:
        totals.update(row["report"]["pass"].get(band, {}))
    return totals
def percent_difference(trial, control):
    return f"{trial - control:+.2f} pp"
arms={}
for artifact in sorted(artifacts, key=lambda a:a["name"]):
    if not artifact["name"].startswith("red-zone-") or artifact.get("expired"):
        continue
    data=load(artifact)
    arms[artifact["name"]]=data
    print(artifact["name"], len(data),"career seasons")
    print_drives(data)
    for season in range(1,5):
        print("Season",season)
        print_drives([row for row in data if row["season"] == season])
    print("Band   Dropbacks  Pressured   Sack      End zone t/target   End zone comp/t    Pass TD/db    Open t/target")
    for band in ["1–5","6–10","11–20","21–35"]:
        p=group_passing(data,band)
        print(band,p["dropbacks"],pct(p["pressured"],p["dropbacks"]),pct(p["sacks"],p["dropbacks"]),
              pct(p["endZoneTargets"],p["throwsAtTarget"]),pct(p["endZoneCompletions"],p["endZoneTargets"]),
              pct(p["scores"],p["dropbacks"]),pct(p["openTargets"],p["throwsAtTarget"]))
if len(arms) == 2:
    control=arms["red-zone-control"]
    trial=arms["red-zone-short-yardage"]
    a=stats(control)[0]
    b=stats(trial)[0]
    print("All seasons, change in TD per red-zone visit",
          percent_difference(100*b["redZoneTouchdowns"]/b["reachedRedZone"],100*a["redZoneTouchdowns"]/a["reachedRedZone"]))
    for seed in sorted({row["seed"] for row in control}):
        a=stats([row for row in control if row["seed"]==seed])[0]
        b=stats([row for row in trial if row["seed"]==seed])[0]
        print(seed, percent_difference(100*b["redZoneTouchdowns"]/b["reachedRedZone"],100*a["redZoneTouchdowns"]/a["reachedRedZone"]))
