import collections
import concurrent.futures
import io
import json
import subprocess
import zipfile

API = "repos/MPags02/sunday-personnel/actions"
RUN = 47475241958

metadata = json.loads(subprocess.check_output(["gh", "api", f"{API}/runs/{RUN}/artifacts"]))
files = {row["name"]: row["id"] for row in metadata["artifacts"] if row["name"].startswith("deep-yac-")}
assert set(files) == {"deep-yac-public-main", "deep-yac-projected-safety-help"}, files

def get(item):
    name, artifact = item
    data = subprocess.check_output(["gh", "api", f"{API}/artifacts/{artifact}/zip"])
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        rows = [json.loads(line) for line in archive.read(archive.namelist()[0]).splitlines()]
    assert len(rows) == 24
    assert sum(row["report"]["games"] for row in rows) == 6528
    by_season = {(row["seed"], row["season"]): row["report"] for row in rows}
    assert len(by_season) == 24
    return name.removeprefix("deep-yac-"), by_season

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as worker:
    arms = dict(worker.map(get, files.items()))
assert arms["public-main"].keys() == arms["projected-safety-help"].keys()

def counts(rows, section):
    total = collections.defaultdict(collections.Counter)
    for row in rows:
        for band, values in row[section].items():
            total[band].update(values)
    return total


short={}
for arm, seasons in arms.items():
    settled=[r for (_,season),r in seasons.items() if season>1]
    short[arm]={"games":sum(r["games"] for r in seasons.values()),"careerSeasons":len(seasons),
                "allCatches":counts(seasons.values(),"catches"),"settledCatches":counts(settled,"catches")}
print(json.dumps(short,sort_keys=True))
