"""Combine the observed restart distributions and the saved, reopened score sequences."""
import argparse
from collections import Counter
import json
from pathlib import Path
from statistics import median


def read(folder, name):
    return json.loads((folder/name).read_text(encoding="utf-8-sig"))


def totals(study):
    scores=study["scores"]
    returned=[s for s in scores if s["outcome"]=="Return"]
    return dict(games=study["games"],safeties=len(scores),
        nextPlay=Counter(s["outcome"] for s in scores),
        specialists=Counter(s["specialistPosition"] for s in scores if s.get("specialistPosition")),
        medianReturn=median(s["returnYards"] for s in returned) if returned else None,
        medianStartAfterReturn=median(s["afterSpot"] for s in returned) if returned else None,
        periodEnd=[s for s in scores if s["scoringSeconds"]==0])


def run(folder):
    public=read(folder,"safety-restarts-public.json")
    fixed=read(folder,"safety-restarts-official-final.json")
    original=read(folder,"safety-film-current.json")
    saved=read(folder,"official-safety-film-final.json")
    older=read(folder,"official-safety-film-prior.json")
    assert saved["archiveHasScore"] and saved["archiveHasNextPlay"]
    assert original==older
    careers={}
    for name in ["Bayou","New"]:
        reopened=read(folder,f"official-safety-reopen-{name}.json")
        restarts=read(folder,f"official-safety-restarts-{name}.json")
        careers[name]=dict(year=reopened["year"], reopenedAtWeek=reopened["week"], restarts=restarts)
    fresh = {str(seed): read(folder, f"fresh-script-{seed}.json") for seed in [31628, 31741, 31967]}
    released = read(folder, "released-script-31967.json")
    new_first = fresh["31967"][0]
    old_first = released[0]
    assert (new_first["week"], new_first["snap"], new_first["score"]) == (
        old_first["week"], old_first["snap"], old_first["score"]
    )
    assert old_first["nextSpot"] == 35 and new_first["subsequentSpot"] == 39
    return dict(public=totals(public), candidate=totals(fixed), nfl=read(folder,"official-safety-kick-cohorts.json"),
                freshSeasons=fresh, releasedFreshSeason31967=released,
                scoringReturn=read(folder,"safety-kick-scoring-return.json"),
                originalFilm=original,reopenedNewFilm=saved,oldRowsUnchanged=True,careers=careers)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    args.output.write_text(json.dumps(run(args.folder),indent=2,ensure_ascii=False)+"\n",encoding="utf8")
