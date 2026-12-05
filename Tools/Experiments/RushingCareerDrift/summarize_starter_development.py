import collections, io, json, subprocess, zipfile

repo="repos/MPags02/sunday-personnel/actions"
run=47470123905
meta=json.loads(subprocess.check_output(["gh","api",f"{repo}/runs/{run}/artifacts"]))
audits=[]
for artifact in meta["artifacts"]:
    if not artifact["name"].startswith("rushing-starter-stages-") or artifact["expired"]:
        continue
    blob=subprocess.check_output(["gh","api",f"{repo}/artifacts/{artifact['id']}/zip"])
    with zipfile.ZipFile(io.BytesIO(blob)) as archive:
        audits.extend(json.loads(line) for line in archive.read(archive.namelist()[0]).splitlines())
print("Coverage",len(audits),"career seasons across",len({x["seed"] for x in audits}),"careers")
assert len(audits)==len({(x["seed"],x["season"]) for x in audits})
def totals(rows,group,key):
    s=collections.Counter()
    for r in rows:
        s.update(r[group].get(key,{}))
    return s
def show(s):
    n=s["count"]
    return f"{n}: {s['awareness']/n:+.2f} A {s['technique']/n:+.2f} T {s['speed']/n:+.2f} S" if n else "0"
phases=("regular season change","retention change","spring and camp change")
for year in range(1,6):
    print(f"Season {year}→{year+1}")
    rows=[x["report"] for x in audits if x["season"]==year]
    follow=[x["report"] for x in audits if x["season"]==year+1]
    if not rows: continue
    for role in ["LB","OT","OG","C","RB","EDGE","DT"]:
        stages="starterTransitions"
        before=totals(rows,"opening","starting "+role)
        after=totals(follow,"opening","starting "+role)
        old=collections.Counter()
        new=collections.Counter()
        tracked=collections.Counter()
        end=collections.Counter()
        for name in ("retained starter","promoted from depth"):
            prefix=f"{role} · {name} · "
            x=totals(rows,stages,prefix+"previous opening")
            y=totals(rows,stages,prefix+"next opening")
            assert x["count"]==y["count"]
            old.update(x); end.update(y)
            if role=="LB":
                print(name, "start",show(x),"end",show(y))
                print("  ", " | ".join(f"{s} {show(totals(rows,stages,prefix+s))}" for s in phases))
            for stage in phases: tracked.update(totals(rows,stages,prefix+stage))
        for group in ("opening roster","later draft","undrafted rookie pool","other arrival"):
            new.update(totals(rows,stages,f"{role} · new to starting depth · {group}"))
        assert end["count"]+new["count"]==after["count"]
        for skill in ("awareness","technique","speed"):
            assert abs(end[skill]+new[skill]-after[skill]) < 0.00001
        if role=="LB": print("new to starting depth",show(new))
        a="awareness"; n=after["count"]
        inside=(end[a]-old[a])/n
        stageDelta=tracked[a]/n
        composition=(old[a]+new[a])/n-before[a]/before["count"]
        observed=after[a]/n-before[a]/before["count"]
        assert abs(observed-(inside+composition)) < 0.000001
        print(f"{role:<4} awareness: total {observed:+.2f}, same players {inside:+.2f} (phases matched {stageDelta:+.2f}), selection {composition:+.2f}")
