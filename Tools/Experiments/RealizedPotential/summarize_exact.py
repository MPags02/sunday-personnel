import argparse
import json

from summarize import examples, leagues, moments

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Verify exact in-game potential ranges")
    parser.add_argument("run", type=int)
    args = parser.parse_args()
    report = {}
    for arm, seed, digest, data in leagues(args.run, seeds={42523}, prefix="calibrated-potential"):
        observed = list(examples(data))
        eligible = [entry for entry in observed if entry[1]]
        buckets = {
            "all": eligible,
            "rookie": [entry for entry in eligible if entry[0]["proYear"] == 1],
            "rookie starter": [entry for entry in eligible if entry[0]["proYear"] == 1 and entry[0]["starting"]],
            "rookie reserve": [entry for entry in eligible if entry[0]["proYear"] == 1 and not entry[0]["starting"]],
        }
        metric = {}
        for bucket, subset in buckets.items():
            metric[bucket] = {}
            for side in ("own", "independent"):
                original = []
                revised = []
                for forecast, _, peak in subset:
                    read = forecast[side]
                    assert read["current"] <= read["calibratedLow"] <= read["calibratedHigh"] <= 99
                    original.append((read["low"], read["high"], peak))
                    revised.append((read["calibratedLow"], read["calibratedHigh"], peak))
                metric[bucket][side] = {"legacy": moments(original), "calibrated": moments(revised)}
        report[arm] = {"seed": seed, "digest": digest, "players": len(data["players"]),
                       "observations": len(observed), "mature": len(eligible), "metrics": metric}
    print(json.dumps({"run": args.run, "arms": report}, indent=2))
