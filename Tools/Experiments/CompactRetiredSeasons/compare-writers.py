"""Check both native retiree index writers used the same exact V8 history."""
import json
from pathlib import Path
from statistics import median
import sys

root=Path(sys.argv[1])
print("# Native retired-history codecs on matched V8 saves")
print()
print("Both writers passed the typed row and metadata checks. Each age uses one shared save and two alternating pairs.")
print()
print("| Career age | Players | Seasons | Frequency-ordered bytes | Single-pass bytes | Frequency median conversion | Single-pass median conversion | Paired change |")
print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
rows_by_age={}
for age in (1,30):
    rows={name: [json.loads((root/f"{age}-{name}-{i}.json").read_text()) for i in (1,2)]
          for name in ("frequency","single-pass")}
    old,new=rows.values()
    reference=old[0]
    stable=("age","players","seasons","sourceBytes","sourceSHA256","legacyRawBytes","legacyRetiredBytes","selectedPlayers")
    assert all(row["writer"]==name and all(row[key]==reference[key] for key in stable)
               for name,records in rows.items() for row in records)
    assert all(row["conversionSeconds"]>0 and row["indexedRetiredBytes"]>0 for row in old+new)
    assert all(group[0]["indexedRetiredBytes"]==group[1]["indexedRetiredBytes"] for group in rows.values())
    delta=median(a["conversionSeconds"]-b["conversionSeconds"] for a,b in zip(new,old))
    print(f"| {age} | {reference['players']:,} | {reference['seasons']:,} | {old[0]['indexedRetiredBytes']:,} | "
          f"{new[0]['indexedRetiredBytes']:,} | {median(row['conversionSeconds'] for row in old):.3f} s | "
          f"{median(row['conversionSeconds'] for row in new):.3f} s | {delta:+.3f} s |")
    rows_by_age[age]=rows
print()
print("| Career age | Measurement | Frequency-ordered | Single-pass |")
print("| ---: | --- | ---: | ---: |")
for age,rows in rows_by_age.items():
    for name,key in (("Compress section","compressionSeconds"),("Open index","indexedOpenSeconds"),("Read 32 named players","selectedIndexedSeconds")):
        def measurement(group):
            return median(median(row[key]) if isinstance(row[key],list) else row[key] for row in group)
        print(f"| {age} | {name} | {measurement(rows['frequency'])*1000:.2f} ms | {measurement(rows['single-pass'])*1000:.2f} ms |")
