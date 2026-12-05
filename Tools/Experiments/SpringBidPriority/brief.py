import json
from pathlib import Path
import sys

result = json.loads(Path(sys.argv[2]).read_text())
label = sys.argv[1]
print(f"{label} comparison on {result['engineRevision']}")
for title, key in (
    ("Highest-ranked planned position", "openingPlannedSearches"),
    ("First funded bid", "firstRoundClubJobs"),
    ("First actual signing", "firstSpringSignings"),
    ("Productive backs and punter openings", "observations"),
):
    print(title, json.dumps(result[key], sort_keys=True))
print("Vacant starting punter jobs", result["punterStartingVacanciesAtOpening"])
print("Same-club funded punter/back comparisons", result["openingPairCount"])
print("Punter bid medians", json.dumps(result["pairedPunterBidMedian"], sort_keys=True))
print("Running back bid medians", json.dumps(result["pairedRunningBackBidMedian"], sort_keys=True))
for seed, targets in result["openingPunterDemandBySeed"].items():
    compact = [[item["player"], item["clubFirstBids"], item["vacantStartingJobs"], item["medianAnnualOffer"]]
               for item in targets]
    print(f"Opening punter focus by target, seed {seed}", json.dumps(compact))
