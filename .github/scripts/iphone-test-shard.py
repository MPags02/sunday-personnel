"""Select and verify the CareerFlowTests methods for hosted iPhone jobs."""
from collections import Counter
from pathlib import Path
import json
import re
from statistics import median
import sys


# Blend observed test seconds from jobs 146368704252 (75%) and 147174233462 / 147174233860 (25%).
# A method with one measured duration uses that value. Unmeasured methods use the median.
SECONDS = {
    "testBoardFilterRowsOpenMenusAndScoutReportsInBothAppearances": 185,
    "testBroadcastBoxScoreWaitsForEachPlay": 46,
    "testCompareQuarterbacksAtAccessibilityTextSize": 203,
    "testCutdownAndOpeningDayFromCamp": 102,
    "testDarkScreensAndEmptyStates": 121,
    "testDraftPickTradeOfferAndFiledRole": 241,
    "testFileEditAndWithdrawWaiverClaimFromFullRoster": 107,
    "testFindLateRoundProspectWithoutScrolling": 75,
    "testFreeAgencyBiddingRoundFromTheOffice": 49,
    "testFullRosterOfferRetainsItsNamedRelease": 117,
    "testInSeasonOfferIsAnsweredWithAVerdictAndTheAgentsFigures": 67,
    "testInjuredReserveWaitingPeriodSurvivesReopeningCareer": 54,
    "testLeagueHistoryAfterTheSeason": 68,
    "testLegacyHonorsFromLeagueHistoryAndSeason": 73,
    "testLinemanCareerProtectionAndReceiverFile": 129,
    "testOpenLeagueFeedAndFollowSeasonHonors": 32,
    "testPlayerFileAreasAndReleaseWithCapConsequences": 80,
    "testPromoteBackupQuarterbackAndKeepItAfterRelaunch": 66,
    "testRecordBookFiltersAndClubCareerLeaders": 106,
    "testRestructureShowsTheFutureChargeAndPostsTheBonus": 80,
    "testRetentionAfterTheSeasonFromTheOffice": 144,
    "testRetentionBoardRefreshesQuotesAfterUsingTheTag": 64,
    "testRetiredPlayersKeepTheClubFilterAndCareerLinks": 53,
    "testRosterTableListsEveryPlayerSortsAndOpensAPlayerFile": 31,
    "testRunningBackStudyShowsItsReadsBesideAnUnstudiedBack": 104,
    "testSavedCareerShelfShowsRecordAndReopens": 140,
    "testScoutDraftBoardAndCompareProspects": 255,
    "testSeasonStatsTableSortsSwitchesGroupsAndOpensAPlayersSeasons": 55,
    "testSplitReturnDepthAndRestoreCoachAtCompactSize": 67,
    "testStartACareerAndHireFromTheJobBoard": 110,
    "testSwitchToDarkAppearanceAndKeepItAfterRelaunch": 56,
    "testTeamLeadersOpenFromTheTeamTabAndSwitchToTheLeague": 33,
    "testTradeFindersPriceARivalPlayerAndShopOneOfOurs": 75,
    "testTransactionHistoryShowsTheSelectedSeason": 47,
    "testWeekOneGameFilmAndBoxScore": 96,
    "testWeeklyStarterInjuryOpensTheAffectedDepthChart": 17,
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
