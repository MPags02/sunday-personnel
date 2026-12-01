"""Compare same-calendar originals up to their first changed event in each game."""
import argparse
from collections import Counter
import csv
from itertools import groupby
import json
from pathlib import Path

def books(source):
    with source.open() as rows:
        for key, plays in groupby(csv.reader(rows,delimiter="\t"), key=lambda p:(p[0],p[1])):
            yield key, list(plays)

def compare(original,candidate):
    counts=Counter()
    examples=[]
    for a,b in zip(books(original),books(candidate),strict=True):
        assert a[0]==b[0]
        counts["games"]+=1
        for old,new in zip(a[1],b[1]):
            if old[3]==new[3]:
                counts["identicalEvents"]+=1
                continue
            assert old[2]==new[2] and old[8:]==new[8:]
            assert old[4]==new[4]=="scrambled" and old[5]==new[5] and 100-int(old[12])<18,(a[0],old,new)
            counts["firstChangeUnderPressure" if old[5]=="1" else "firstChangeClean"]+=1
            counts["firstChangesWithDifferentGain"]+=old[6]!=new[6]
            counts["firstChangesWithSameGain"]+=old[6]==new[6]
            counts["firstPreviouslyScored"]+=int(old[7])>=6
            counts["firstStillScored"]+=int(new[7])>=6
            if len(examples)<14:
                examples.append({"calendar":int(old[0]),"fixture":int(old[1]),"snap":int(old[2]),
                                 "passer":int(old[8]),"pressure":old[5]=="1","down":int(old[10]),
                                 "toGo":int(old[11]),"goal":100-int(old[12]),"quarter":int(old[13]),
                                 "seconds":int(old[14]),"oldGain":int(old[6]),"newGain":int(new[6])})
            break
        else:
            assert len(a[1])==len(b[1])
            counts["entireGameIdentical"]+=1
    return {"counts":dict(counts),"firstChangedPlays":examples}

if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    for name in ("original","candidate","output"):
        args.add_argument(name,type=Path)
    p=args.parse_args()
    p.output.write_text(json.dumps(compare(p.original,p.candidate),indent=2)+"\n")
