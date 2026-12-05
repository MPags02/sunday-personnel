import collections,io,json,subprocess,zipfile
repo="repos/MPags02/sunday-personnel/actions"
run=47471968687
info=json.loads(subprocess.check_output(["gh","api",f"{repo}/runs/{run}/artifacts"]))
data=[]
for artifact in info["artifacts"]:
    if artifact["expired"] or not artifact["name"].startswith("matched-handoff-mechanics-"):
        continue
    blob=subprocess.check_output(["gh","api",f"{repo}/artifacts/{artifact['id']}/zip"])
    with zipfile.ZipFile(io.BytesIO(blob)) as archive:
        data.extend(json.loads(line) for line in archive.read(archive.namelist()[0]).splitlines())
assert len({row["seed"] for row in data})==len(data)
def report(rows,tag):
    counts=collections.defaultdict(collections.Counter)
    for row in rows:
        for arm, measures in row["totals"].items():
            counts[arm].update(measures)
    for arm, row in sorted(counts.items()):
        print(tag,arm,*[row[k] for k in ("runs","yards","stuffed","explosives","changedLane","changedFirstDefender")],f'{row["yards"]/row["runs"]:.4f}')
    return counts
for row in data: report([row],row["seed"])
report(data,"pooled")
print("Cohorts",len(data))
