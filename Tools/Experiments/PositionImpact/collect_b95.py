import concurrent.futures,io,json,subprocess,zipfile
api="repos/MPags02/sunday-personnel/actions"
raw=json.loads(subprocess.check_output(["gh","api",f"{api}/runs/47476977791/artifacts"]))["artifacts"]
files={r["name"]:r["id"] for r in raw}
assert set(files)=={"position-impact-first-eight","position-impact-second-eight"}
def extract(artifact):
    data=subprocess.check_output(["gh","api",f"{api}/artifacts/{artifact}/zip"])
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        lines=z.read(z.namelist()[0]).splitlines()
    assert len(lines)==2448
    return lines
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as worker:
    first, second = list(worker.map(extract,files.values()))
module={"__name__":"position_summarizer"}
exec(subprocess.check_output(["git","show","c332c5d1:Tools/Experiments/PositionImpact/summarize.py"]),module)
result=module["summarize"](first+second)
assert set(result)=={"RB","LB","TE"},list(result)
assert all(a["paired_games"]==272 and a["calendars"]==16 for pos in result.values() for a in pos.values())
print(json.dumps(result,sort_keys=True))
