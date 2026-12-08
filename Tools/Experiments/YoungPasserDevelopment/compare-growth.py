"""Verify the original careers and summarize the replayed young quarterback fixtures."""
from collections import defaultdict
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import mean
import subprocess
import sys
from zipfile import ZipFile

PASSER = run_path(str(Path(__file__).with_name("current-release-passer.py")))
BASELINES = {
    16142907101: "fdc79d0f0d8f40228e5a7136905fd5dc9fb5541e76b62b908b3ca509b968f3ae",
    16141729364: "2dd54eabc6984d6153f00f3249901cf96610493abf8958ce3a2c1e87f4817b1d",
    16143828338: "355ffe83c4bdfb47d3eeed8c9acd874413de773fe6fadefa52bbb3f1a07575cf",
}
BOX_FIELDS = ("attempts", "completions", "passingYards", "passingTD", "interceptions", "sacks", "sackYards")


def unpack_baselines(directory):
    directory.mkdir()
    for artifact, digest in BASELINES.items():
        data = subprocess.check_output(["gh", "api", f"repos/{{owner}}/{{repo}}/actions/artifacts/{artifact}/zip"])
        assert sha256(data).hexdigest() == digest
        with ZipFile(BytesIO(data)) as archive:
            ledgers = [name for name in archive.namelist() if name.endswith(".jsonl")]
            assert len(ledgers) == 1
            (directory / f"{artifact}.jsonl").write_bytes(archive.read(ledgers[0]))


def replay_pairs(directory, original):
    seen, player_seasons, fixtures = set(), defaultdict(list), 0
    for path in sorted(directory.glob("*.jsonl")):
        for line in path.read_text().splitlines():
            row = json.loads(line)
            key = row["seed"], row["offset"]
            assert key not in seen and row["year"] == original[key]["year"]
            seen.add(key)
            eligible = row["eligible"]
            if row["offset"] == 0:
                assert eligible == {} and row["pairs"] == []
            else:
                prior = {p["id"]: p for p in original[(key[0], key[1] - 1)]["passers"]}
                current = {p["id"]: p for p in original[key]["passers"]}
                for id, entry in eligible.items():
                    before, after = prior[int(id)], current[int(id)]
                    assert before["attempts"] >= 200 and before["clubs"] == [entry["club"]]
                    assert before["openingDepth"] == after["openingDepth"] == 1
                    assert before["openingClub"] == after["openingClub"] == entry["club"]
                    assert 22 <= after["age"] == entry["age"] <= 24 and after["age"] == before["age"] + 1
                    assert all(0 <= entry[k] <= 100 for k in ("power", "technique", "awareness"))
            replays = set()
            matchup = {}
            for pair in row["pairs"]:
                id, fixture = pair["player"], pair["fixture"]
                assert (fixture, id) not in replays and 1 <= pair["week"] <= 18
                replays.add((fixture, id))
                same_fixture = pair["week"], pair["fixtureSeed"], sorted((pair["club"], pair["opponent"]))
                assert matchup.setdefault(fixture, same_fixture) == same_fixture
                assert pair["club"] == eligible[str(id)]["club"] and pair["opponent"] != pair["club"]
                assert pair["gradeChange"] <= 1e-9
                for arm in ("control", "halfGrowth"):
                    result = pair[arm]
                    line = result["line"]
                    assert all(type(line[field]) is int for field in BOX_FIELDS)
                    assert 0 <= line["completions"] <= line["attempts"]
                    assert min(line[field] for field in ("passingTD", "interceptions", "sacks", "sackYards", "scrambles")) >= 0
                    assert 0 <= result["sacksUnderPressure"] <= min(result["pressured"], line["sacks"])
                    assert 0 <= result["pressured"] <= result["charted"] <= line["attempts"] + line["sacks"] + line["scrambles"]
                player_seasons[key + (id,)].append(pair)
            assert row["unchangedFixtures"] == len(matchup)
            fixtures += len(matchup)
    assert seen == original.keys() and fixtures > 0
    return player_seasons, fixtures


def rates(pairs, arm):
    rows = [pair[arm] for pair in pairs]
    totals = {field: sum(row["line"][field] for row in rows) for field in BOX_FIELDS}
    attempts, sacks = totals["attempts"], totals["sacks"]
    pressured = sum(row["pressured"] for row in rows)
    assert attempts > 0
    return (PASSER["any_a"](totals), 100 * totals["completions"] / attempts, 100 * sacks / (attempts + sacks),
            attempts, 100 * sum(row["sacksUnderPressure"] for row in rows) / pressured if pressured else None)


def interval(differences):
    seeds = defaultdict(list)
    for seed, delta in differences:
        seeds[seed].append(delta)
    assert len(seeds) == 6
    combined = [(len(values), sum(values)) for _, values in sorted(seeds.items())]
    rng = Random(390)
    trials = []
    for _ in range(6000):
        sample = rng.choices(combined, k=len(combined))
        trials.append(sum(value for _, value in sample) / sum(count for count, _ in sample))
    trials.sort()
    return trials[150], trials[5849]


def main(reference, observed, pairs_path):
    original, measured = (PASSER["validate"](Path(path)) for path in (reference, observed))
    assert measured == original
    player_seasons, fixtures = replay_pairs(Path(pairs_path), original)
    matched = {
        key: comparisons for key, comparisons in player_seasons.items()
        if sum(pair["control"]["line"]["attempts"] for pair in comparisons) >= 100
    }
    assert matched and all(sum(p["halfGrowth"]["line"]["attempts"] for p in rows) > 0 for rows in matched.values())
    records = [(key[0], rates(rows, "control"), rates(rows, "halfGrowth")) for key, rows in matched.items()]
    columns = ("ANY/A", "Completion rate (pp)", "Sack rate (pp)", "Attempts in matched fixtures", "Sacks per pressure (pp)")
    print("# Attenuating young quarterback passing development on fixed fixtures\n")
    print(f"All 54 original passer seasons match the archived release. {fixtures:,} unique seed/season/fixture "
          "controls reproduced the full game record. Each trial changes only the chosen quarterback.\n")
    print(f"{len(matched)} returning age-22–24 opening QB1 player-seasons had at least 100 control attempts "
          "in the eligible fixtures. Their game-day passer rating shift in the three traits was "
          f"{mean(p['gradeChange'] for rows in matched.values() for p in rows):+.3f} overall points on average.\n")
    print("| Measure | Control | Half positive gain | Paired change | 95% interval |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for i, label in enumerate(columns):
        available = [(seed, old[i], new[i]) for seed, old, new in records if old[i] is not None and new[i] is not None]
        differences = [(seed, new - old) for seed, old, new in available]
        low, high = interval(differences)
        print(f"| {label} | {mean(old for _, old, _ in available):.3f} | {mean(new for _, _, new in available):.3f} | "
              f"{mean(change for _, change in differences):+.3f} | {low:+.3f} to {high:+.3f} |")
    print()
    print("Intervals resample the six careers. Rates give equal weight to player-seasons. This test measures "
          "the direct effects of the three ratings on already scheduled games with the original rosters. "
          "The full career still uses the unmodified development and roster rules.")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "download":
        unpack_baselines(Path(sys.argv[2]))
    else:
        main(*sys.argv[1:])
