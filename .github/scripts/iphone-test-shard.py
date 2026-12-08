"""Select and verify the CareerFlowTests methods for hosted iPhone jobs."""
from collections import Counter
from pathlib import Path
import json
import re
from statistics import median
import sys


# Rounded test durations from GitHub Actions job 146368704252. New methods use the median.
SECONDS = {
    "testBoardFilterRowsOpenMenusAndScoutReportsInBothAppearances": 169,
    "testBroadcastBoxScoreWaitsForEachPlay": 46,
    "testCompareQuarterbacksAtAccessibilityTextSize": 186,
    "testCutdownAndOpeningDayFromCamp": 102,
    "testDarkScreensAndEmptyStates": 115,
    "testDraftPickTradeOfferAndFiledRole": 236,
    "testFileEditAndWithdrawWaiverClaimFromFullRoster": 103,
    "testFindLateRoundProspectWithoutScrolling": 69,
    "testFreeAgencyBiddingRoundFromTheOffice": 48,
    "testFullRosterOfferRetainsItsNamedRelease": 127,
    "testInSeasonOfferIsAnsweredWithAVerdictAndTheAgentsFigures": 70,
    "testInjuredReserveWaitingPeriodSurvivesReopeningCareer": 54,
    "testLeagueHistoryAfterTheSeason": 54,
    "testLinemanCareerProtectionAndReceiverFile": 127,
    "testOpenLeagueFeedAndFollowSeasonHonors": 28,
    "testPlayerFileAreasAndReleaseWithCapConsequences": 83,
    "testPromoteBackupQuarterbackAndKeepItAfterRelaunch": 64,
    "testRetentionAfterTheSeasonFromTheOffice": 149,
    "testRosterTableListsEveryPlayerSortsAndOpensAPlayerFile": 31,
    "testRunningBackStudyShowsItsReadsBesideAnUnstudiedBack": 119,
    "testSavedCareerShelfShowsRecordAndReopens": 170,
    "testScoutDraftBoardAndCompareProspects": 255,
    "testSeasonStatsTableSortsSwitchesGroupsAndOpensAPlayersSeasons": 57,
    "testSplitReturnDepthAndRestoreCoachAtCompactSize": 66,
    "testStartACareerAndHireFromTheJobBoard": 108,
    "testSwitchToDarkAppearanceAndKeepItAfterRelaunch": 55,
    "testTeamLeadersOpenFromTheTeamTabAndSwitchToTheLeague": 29,
    "testTradeFindersPriceARivalPlayerAndShopOneOfOurs": 75,
    "testWeekOneGameFilmAndBoxScore": 97,
    "testWeeklyStarterInjuryOpensTheAffectedDepthChart": 18,
}


def shards(source: str) -> list[list[str]]:
    methods = re.findall(r"^\s*func (test\w+)\s*\(\s*\)", source, flags=re.MULTILINE)
    methods = [name for name in methods if not name.startswith("testTapThrough")]
    if len(methods) < 2 or len(set(methods)) != len(methods):
        raise ValueError("Expected at least two distinct normal CareerFlowTests methods")

    estimate = median(SECONDS.values())
    groups: list[list[str]] = [[], []]
    duration = [0.0, 0.0]
    weighted = [(name, SECONDS.get(name, estimate)) for name in methods]
    for name, seconds in sorted(weighted, key=lambda item: (-item[1], item[0])):
        shard = 0 if duration[0] <= duration[1] else 1
        groups[shard].append(name)
        duration[shard] += seconds
    return [sorted(group) for group in groups]


def verify(expected: list[str], result: dict) -> None:
    if not expected or len(expected) != len(set(expected)):
        raise ValueError("The expected iPhone tests must be nonempty and distinct")

    counts: Counter[str] = Counter()
    incomplete: list[str] = []
    nodes = list(result["testNodes"])
    while nodes:
        node = nodes.pop()
        nodes.extend(node.get("children", []))
        if node["nodeType"] != "Test Case":
            continue
        identifier = node.get("nodeIdentifier", "")
        match = re.fullmatch(r"CareerFlowTests/(test\w+)\(\)", identifier)
        if not match:
            raise ValueError(f"Unexpected XCTest identifier: {identifier!r}")
        name = match.group(1)
        counts[name] += 1
        status = node.get("result")
        if status not in {"Passed", "Expected Failure"}:
            incomplete.append(f"{name} ({status})")

    expected_names = set(expected)
    missing = sorted(expected_names - counts.keys())
    extra = sorted(counts.keys() - expected_names)
    repeated = sorted(name for name, count in counts.items() if count > 1)
    details = [f"{label}: {', '.join(names)}" for label, names in (
        ("Missing", missing), ("Unexpected", extra), ("Repeated", repeated), ("Incomplete", sorted(incomplete))
    ) if names]
    if details:
        raise ValueError("iPhone shard coverage mismatch\n" + "\n".join(details))
    print(f"Verified {len(expected)} iPhone tests in the result bundle")


if __name__ == "__main__":
    mode, path = sys.argv[1:]
    source = Path(path).read_text()
    try:
        if mode == "verify":
            verify(source.splitlines(), json.load(sys.stdin))
        else:
            assignment = {"first": 0, "second": 1}[mode]
            print("\n".join(shards(source)[assignment]))
    except (KeyError, ValueError) as error:
        sys.exit(str(error))
