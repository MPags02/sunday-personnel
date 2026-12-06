"""Measure the final draft action without changing the released engine."""
import json
import pathlib
import statistics
import sys

START = "    internal mutating func advanceDraft(calls: DraftClockMarket) throws {\n"
TRANSITION = r'''        guard var board = draft else { throw DraftError.unavailable }
        for index in board.board.indices where board.board[index].teamID == nil {
            board.board[index].fileSkillRatings(currentClub: userClub)
        }
        draft = board
        market?.freeAgents.append(contentsOf: board.board.filter { $0.teamID == nil }.map(\.athlete))
        market?.phase = .camp
        runTrainingCamp()
        runSellerDesk()
        runOffseasonTradeDesk(window: 3)
        recoverMedicalTime(weeks: MedicalCalendar.toCamp, ending: "Summer \(year + 1) · before camp")
        openCampHoldouts()
'''
STAGES = (
    "remainingRivalPicks",
    "undraftedFiles",
    "trainingCamp",
    "sellerDesk",
    "offseasonTradeDesk",
    "medicalRecovery",
    "campHoldouts",
)


def add_trace(path):
    source = path.read_text()
    assert source.count(START) == source.count(TRANSITION) == 1
    transition = '''        var stageStart = advanceStarted
        var sections: [String: UInt64] = [:]
        func mark(_ name: String) {
            let now = DispatchTime.now().uptimeNanoseconds
            sections[name] = now - stageStart
            stageStart = now
        }
        mark("remainingRivalPicks")
''' + TRANSITION
    for call, stage in zip(TRANSITION.splitlines()[-6:], STAGES[1:]):
        transition = transition.replace(call + "\n", call + f'\n        mark("{stage}")\n', 1)
    transition += '''        let report = try JSONSerialization.data(withJSONObject: sections, options: .sortedKeys)
        FileHandle.standardError.write(report + Data([10]))
'''
    source = source.replace(START, START + "        let advanceStarted = DispatchTime.now().uptimeNanoseconds\n")
    path.write_text(source.replace(TRANSITION, transition))


def summarize(folder, season):
    baseline = [json.loads((folder / f"control-{index}.json").read_text()) for index in range(1, 3)]
    picks = [json.loads((folder / f"trace-{index}.json").read_text()) for index in range(1, 4)]
    sections = [json.loads((folder / f"sections-{index}.json").read_text()) for index in range(1, 4)]
    lengths = {len(sample) for sample in baseline + picks}
    assert len(lengths) == 1 and min(lengths) > 1
    assert all(set(sample) == set(STAGES) for sample in sections)
    nested_seconds = [{name: ns / 1e9 for name, ns in trace.items()} for trace in sections]
    unattributed = [pick[-1] - sum(trace.values()) for pick, trace in zip(picks, nested_seconds)]
    assert all(value >= 0 for value in unattributed)
    output = {
        "season": season,
        "gmActions": len(picks[0]),
        "controlEarlierMedianSeconds": [statistics.median(row[:-1]) for row in baseline],
        "controlFinalActionSeconds": [row[-1] for row in baseline],
        "profiledFinalActionSeconds": [row[-1] for row in picks],
        "stageMedianSeconds": {
            name: statistics.median(row[name] for row in nested_seconds)
            for name in STAGES
        },
        "stageTrialsSeconds": nested_seconds,
        "otherFinalActionSeconds": unattributed,
    }
    print(json.dumps(output, sort_keys=True))


if __name__ == "__main__":
    if sys.argv[1] == "instrument":
        add_trace(pathlib.Path(sys.argv[2]))
    elif sys.argv[1] == "summarize":
        summarize(pathlib.Path(sys.argv[2]), int(sys.argv[3]))
    else:
        raise SystemExit("Expected instrument or summarize")
