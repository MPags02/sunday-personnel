"""Profile the spring market in a disposable copy of the released source."""
import difflib
import json
from pathlib import Path
from statistics import median
import sys


START = "    internal mutating func resolveMarketRound(settlingWaivers: Bool, automaticCampRecruitment: Bool = false) throws {\n"
END = "    /// Bids the GM has not placed first settle in the order of the independent public read agents price with."
STAGES = (
    "roundPreparation",
    "rivalPlanning",
    "settlementSetup",
    "bidDispatch",
    "offerPriority",
    "bidSettlement",
    "roundCleanup",
    "resultsFiling",
)


def once(source, before, after):
    if source.count(before) != 1:
        raise ValueError(f"Expected one source anchor: {before.strip()}")
    return source.replace(before, after, 1)


def instrument(path):
    source = path.read_text()
    start = source.index(START)
    end = source.index(END, start)
    original = source[start:end]
    setup = """        var stageStart = DispatchTime.now().uptimeNanoseconds
        var stageNanoseconds: [String: UInt64] = [:]
        func markSpringStage(_ name: String) {
            let now = DispatchTime.now().uptimeNanoseconds
            stageNanoseconds[name, default: 0] += now - stageStart
            stageStart = now
        }
"""
    segment = once(original, START, START + setup)
    plan = next(line for line in original.splitlines(keepends=True) if "let plan = regular.isEmpty" in line)
    segment = once(segment, plan, '        markSpringStage("roundPreparation")\n' + plan
                   + '        markSpringStage("rivalPlanning")\n')
    segment = once(segment, "        let freeAgency = m.phase == .freeAgency\n",
                   "        let traceRound = m.round\n        let freeAgency = m.phase == .freeAgency\n")
    segment = once(segment, "        repeat {\n",
                   '        markSpringStage("settlementSetup")\n        repeat {\n')
    segment = once(segment, "            guard !bids.isEmpty else { break }\n",
                   '            markSpringStage("bidDispatch")\n            guard !bids.isEmpty else { break }\n')
    segment = once(segment, "            userOffers = []\n",
                   '            userOffers = []\n            markSpringStage("offerPriority")\n')
    segment = once(segment, "        } while (freeAgency || recruiting || reviewing) && searches.contains(where: \\.active)\n",
                   '            markSpringStage("bidSettlement")\n'
                   "        } while (freeAgency || recruiting || reviewing) && searches.contains(where: \\.active)\n")
    segment = once(segment, "        if freeAgency {\n            if let user {\n",
                   '        markSpringStage("roundCleanup")\n        if freeAgency {\n            if let user {\n')
    epilogue = """        markSpringStage("resultsFiling")
        if freeAgency {
            let trace: [String: Any] = ["round": traceRound, "nanoseconds": stageNanoseconds]
            let payload = try JSONSerialization.data(withJSONObject: trace, options: .sortedKeys)
            FileHandle.standardError.write(payload + Data([10]))
        }
"""
    segment = once(segment, "        market = m\n", "        market = m\n" + epilogue)
    result = source[:start] + segment + source[end:]
    changes = difflib.SequenceMatcher(a=source.splitlines(), b=result.splitlines(), autojunk=False)
    if any(operation not in {"equal", "insert"} for operation, *_ in changes.get_opcodes()):
        raise ValueError("Profiling changed an existing engine line")
    path.write_text(result)


def read_json(path):
    return json.loads(path.read_text())


def summarize(directory, age):
    baseline = [read_json(directory / f"control-{i}.json") for i in range(1, 3)]
    profiles = [read_json(directory / f"trace-{i}.json") for i in range(1, 4)]
    assert all(len(result) == 6 and all(value > 0 for value in result) for result in baseline + profiles)
    totals = []
    rounds = []
    for i, timings in enumerate(profiles, 1):
        rows = [json.loads(line) for line in (directory / f"stages-{i}.jsonl").read_text().splitlines()]
        assert len(rows) == 6
        indices = [row["round"] for row in rows]
        assert indices == list(range(indices[0], indices[0] + 6))
        trial = []
        for row, wall in zip(rows, timings):
            durations = row["nanoseconds"]
            assert set(durations) <= set(STAGES)
            assert {"roundPreparation", "rivalPlanning", "settlementSetup", "bidDispatch", "roundCleanup", "resultsFiling"} <= set(durations)
            assert ("bidSettlement" in durations) == ("offerPriority" in durations)
            assert all(isinstance(value, int) and value >= 0 for value in durations.values())
            assert sum(durations.values()) < wall * 1_000_000_000
            trial.append({name: durations.get(name, 0) / 1e9 for name in STAGES})
        totals.append({name: sum(row[name] for row in trial) for name in STAGES})
        rounds.append(trial)
    result = {
        "season": age,
        "control_six_round_seconds": [sum(timing) for timing in baseline],
        "profile_six_round_seconds": [sum(timing) for timing in profiles],
        "median_stage_seconds": {name: median(trial[name] for trial in totals) for name in STAGES},
        "median_stage_by_round_seconds": [
            {name: median(trial[index][name] for trial in rounds) for name in STAGES}
            for index in range(6)
        ],
        "median_unattributed_seconds": median(
            sum(wall) - sum(stages.values()) for wall, stages in zip(profiles, totals)
        ),
    }
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    operation = sys.argv[1]
    if operation == "instrument":
        instrument(Path(sys.argv[2]))
    elif operation == "summarize":
        summarize(Path(sys.argv[2]), int(sys.argv[3]))
    else:
        raise SystemExit("Expected instrument or summarize")
