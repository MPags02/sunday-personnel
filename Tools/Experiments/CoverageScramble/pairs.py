"""Compare complete gamebooks up to the first changed action in each actual game."""

import argparse
import csv
from collections import Counter, defaultdict
import json
from pathlib import Path


def books(path):
    games = defaultdict(list)
    with path.open() as f:
        for row in csv.reader(f, delimiter="\t"):
            games[tuple(map(int,row[:2]))].append(row)
    return games


def compare(before, after):
    old, new = books(before), books(after)
    assert set(old)==set(new)
    counts, causes, examples = Counter(), Counter(), []
    for key in sorted(old):
        counts["games"]+=1
        for a,b in zip(old[key],new[key]):
            if a[3] != b[3]:
                assert a[2]==b[2] and a[8:]==b[8:],(key,a,b)
                assert a[4] in ("caught","incomplete","intercepted","thrownAway") and b[4]=="scrambled" and a[5]==b[5]=="0",(key,a,b)
                causes[a[4]] += 1
                counts["firstChangeWasChoiceOnOriginalCall"]+=1
                counts["earlierFirstDowns"]+=a[4]=="caught" and int(a[6])>=int(a[11])
                counts["runFirstDowns"]+=int(b[6])>=int(b[11])
                counts["earlierOffensiveTDs"]+=a[4]=="caught" and int(a[7])>=6
                counts["runTDs"]+=int(b[7])>=6
                if len(examples)<12:
                    examples.append({"calendar":key[0],"game":key[1],"play":int(a[2]),"passer":int(a[8]),"down":int(a[10]),"toGo":int(a[11]),
                                     "spot":int(a[12]),"quarter":int(a[13]),"seconds":int(a[14]),"former":a[4],"formerYards":int(a[6]),"runYards":int(b[6])})
                break
            counts["identicalEvents"]+=1
            if a[4]!="-":
                counts["identicalDropbacks"]+=1
                counts["identicalPressures"]+=a[5]=="1"
                counts["identicalSacks"]+=a[4]=="sacked"
                counts["identicalPressuredRuns"]+=a[4]=="scrambled" and a[5]=="1"
        else:
            assert len(old[key])==len(new[key])
            counts["entireBookIdentical"]+=1
    return {"totals":dict(counts),"firstDifference":dict(causes),"witnesses":examples}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for arg in ("before","after","output"):
        p.add_argument(arg,type=Path)
    a=p.parse_args()
    a.output.write_text(json.dumps(compare(a.before,a.after),indent=2))
