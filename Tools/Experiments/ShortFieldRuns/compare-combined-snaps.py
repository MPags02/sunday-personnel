"""Require the combined snap ledger to reproduce the two separate changes."""
import json
from pathlib import Path
from sys import argv
from collections import Counter

FIELDS=("pair","spot","down","toGo","repetition")
RUNS={"Other handoffs","Option handoffs","Designed keeps","QB sneaks"}

def ledger(directory,arm):
    path=directory/f"snaps-{arm}"/"snaps.jsonl"
    result={}
    with path.open() as lines:
        for line in lines:
            row=json.loads(line)
            key=tuple(row["input"][field] for field in FIELDS)
            if key in result:
                raise ValueError(f"Duplicate input {key} in {arm}")
            result[key]=row
    if len(result)!=34560:
        raise ValueError(f"Incomplete {arm} ledger")
    return result

def compare(root):
    control,assigned,crease,combined=(ledger(root,arm) for arm in ("released","assigned","crease","combined"))
    if not control.keys()==assigned.keys()==crease.keys()==combined.keys():
        raise ValueError("Different input grids")
    movement=Counter()
    for key,original in control.items():
        a,b,actual=assigned[key],crease[key],combined[key]
        if a!=original and b!=original:
            raise ValueError(f"The separate trials affected the same input {key}")
        expected=a if a!=original else b
        if actual!=expected:
            raise ValueError(f"Unexpected interaction on input {key}")
        movement["penetrationChanged"]+=a!=original
        movement["creaseChanged"]+=b!=original
        if 5<=original["input"]["spot"]<=9 and original.get("runType") in RUNS:
            movement["officialRuns"]+=1
            for name,row in (("control",original),("combined",actual)):
                movement[f"{name}NoGain"]+=row["yards"]<=0
                movement[f"{name}Touchdowns"]+=row["score"]
                movement[f"{name}Yards"]+=row["yards"]
    return dict(movement)

if __name__=="__main__":
    print(json.dumps(compare(Path(argv[1])),indent=2))
