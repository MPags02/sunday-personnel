"""Compare preseason potential reads with the best later overall observed in replayed careers."""
import argparse
import hashlib
import io
import json
import math
import statistics
import subprocess
import zipfile
from collections import defaultdict

REPO = "repos/MPags02/sunday-personnel"
TRAIN = {42511, 42513}
HOLDOUT = {42517, 42519}
ARMS = ("released", "projected-331")
METHODS = ("ageOnly", "depthAndWork", "depthWithoutMaintenance")

def gh(*parts):
    return subprocess.check_output(["gh", "api", *parts])

def leagues(run, seeds=None, prefix="realized-potential"):
    files = json.loads(gh(f"{REPO}/actions/runs/{run}/artifacts", "-f", "per_page=100", "-X", "GET"))["artifacts"]
    found = {item["name"]: item for item in files if not item["expired"]}
    for arm in ARMS:
        for seed in sorted(TRAIN | HOLDOUT if seeds is None else seeds):
            key = f"{prefix}-{arm}-{seed}"
            if key not in found:
                continue
            item = found[key]
            blob = gh(f"{REPO}/actions/artifacts/{item['id']}/zip")
            assert "sha256:" + hashlib.sha256(blob).hexdigest() == item["digest"], key
            with zipfile.ZipFile(io.BytesIO(blob)) as archive:
                data = json.loads(archive.read(f"{arm}-{seed}.json"))
            assert data["seed"] == seed and data["completedSeasons"] == 8
            assert sum(data["draftClasses"].values()) == len(data["players"])
            yield arm, seed, item["digest"], data

def examples(career):
    for trace in career["players"]:
        grades = trace["grades"]
        for forecast in trace["forecasts"]:
            later = [grade for grade in grades if grade["year"] >= forecast["year"]]
            if not later:
                continue
            decline = 30 if forecast["position"] in {"QB", "K", "P"} else 28
            if forecast["age"] >= decline:
                continue
            mature = max(grade["age"] for grade in later if grade["rostered"]) >= 27
            peak = max(grade["overall"] for grade in later if grade["rostered"])
            yield forecast, mature, peak

def moments(triples):
    largest = len(triples)
    if largest == 0:
        return {"n": 0}
    center = [(lo + hi) / 2 - actual for lo, hi, actual in triples]
    return {
        "n": largest,
        "within": sum(lo <= actual <= hi for lo, hi, actual in triples) / largest,
        "below": sum(actual < lo for lo, _, actual in triples) / largest,
        "above": sum(actual > hi for _, hi, actual in triples) / largest,
        "meanWidth": statistics.fmean(hi-lo for lo,hi,_ in triples),
        "bias": statistics.fmean(center),
        "mae": statistics.fmean(abs(item) for item in center),
    }

def interval_offsets(examples, method, observer):
    errors = [peak - forecast[observer][method] for forecast, peak in examples]
    if len(errors) < 5:
        raise ValueError("Insufficient mature players for interval offsets")
    quantiles = statistics.quantiles(errors, n=100, method="inclusive")
    return {"low": round(quantiles[14], 2), "high": round(quantiles[84], 2)}

def draw_interval(read, method, offsets):
    prediction = read[method]
    floor = read["current"]
    low = max(floor, min(99, math.floor(prediction + offsets["low"])))
    high = max(low, min(99, math.ceil(prediction + offsets["high"])))
    return low, high

def score(examples, method, observer, bands):
    if method == "released":
        return moments([(row[observer]["low"], row[observer]["high"], peak) for row, peak in examples])
    return moments([(*draw_interval(row[observer], method, bands[observer][method]), peak) for row, peak in examples])

def model_data(runs):
    data = {}
    for arm, seed, digest, career in runs:
        rows = list(examples(career))
        mature = [(forecast, peak) for forecast, reaches_27, peak in rows if reaches_27]
        data[arm, seed] = {
            "artifactDigest": digest,
            "draftClasses": career["draftClasses"],
            "players": len(career["players"]),
            "observations": len(rows),
            "mature": mature,
        }
    return data

def summarize(runs):
    data = model_data(runs)
    training = [entry for seed in TRAIN for entry in data.get(("released", seed), {}).get("mature", [])]
    bands = ({observer: {method: interval_offsets(training, method, observer) for method in METHODS}
              for observer in ("own", "independent")} if training and all(("released", seed) in data for seed in TRAIN) else {})
    found = {f"{arm}-{seed}": {k: v for k, v in row.items() if k != "mature"} | {"matureObservations": len(row["mature"])}
             for (arm, seed), row in data.items()}
    breakdown = {}
    for arm in ARMS:
        for label, seeds in (("training", TRAIN), ("holdout", HOLDOUT)):
            sample = [entry for seed in seeds for entry in data.get((arm, seed), {}).get("mature", [])]
            if not sample:
                continue
            buckets = {"all": sample}
            for season in range(1, 6):
                buckets[season] = [entry for entry in sample if entry[0]["proYear"] == season]
            buckets["rookie starter"] = [entry for entry in sample if entry[0]["proYear"] == 1 and entry[0]["starting"]]
            buckets["rookie reserve"] = [entry for entry in sample if entry[0]["proYear"] == 1 and not entry[0]["starting"]]
            observer_keys = ("own", "independent")
            breakdown[arm, label] = {name: {observer: {method: score(rows, method, observer, bands)
                                                        for method in ("released", *METHODS) if method == "released" or bands}
                                            for observer in observer_keys}
                                     for name, rows in buckets.items()}
    return {"runInputs": found, "trainingIntervalOffsets": bands,
            "results": {f"{arm}-{label}": value for (arm, label), value in breakdown.items()}}

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=int)
    args = parser.parse_args()
    print(json.dumps(summarize(leagues(args.run)), indent=2))
