"""Select and verify the CareerFlowTests methods for hosted iPhone jobs."""
from collections import Counter
from pathlib import Path
import json
import re
from statistics import median
import sys


# For each test, use the slower available result from the hosted checks
# or from the Mac Build 6 gate on 450b24f7. Unmeasured methods use the median.
SHARDS = ("first", "second", "third")
SECONDS = {
    "testASpringOfferIsConfirmedAndTheRoundShowsHowItEnded": 69,
    "testBoardFilterRowsOpenMenusAndScoutReportsInBothAppearances": 252,
    "testBroadcastBoxScoreWaitsForEachPlay": 77,
    "testCompareQuarterbacksAtAccessibilityTextSize": 269,
    "testCutdownAndOpeningDayFromCamp": 151,
    "testDarkScreensAndEmptyStates": 172,
    "testDraftPickTradeOfferAndFiledRole": 368,
    "testFileEditAndWithdrawWaiverClaimFromFullRoster": 127,
    "testFindLateRoundProspectWithoutScrolling": 68,
    "testFreeAgencyBiddingRoundFromTheOffice": 65,
    "testFullRosterOfferRetainsItsNamedRelease": 167,
    "testInSeasonOfferIsAnsweredWithAVerdictAndTheAgentsFigures": 93,
    "testInjuredReserveWaitingPeriodSurvivesReopeningCareer": 67,
    "testLeagueHistoryAfterTheSeason": 188,
    "testLeagueWireCountsMovesByKindAndShowsTheGMCareerAndCoachingHires": 66,
    "testLegacyHonorsFromLeagueHistoryAndSeason": 107,
    "testLinemanCareerProtectionAndReceiverFile": 138,
    "testOpenLeagueFeedAndFollowSeasonHonors": 40,
    "testPlayerFileAreasAndReleaseWithCapConsequences": 109,
    "testPromoteBackupQuarterbackAndKeepItAfterRelaunch": 74,
    "testRecordBookFiltersAndClubCareerLeaders": 79,
    "testRestructureShowsTheFutureChargeAndPostsTheBonus": 87,
    "testRetentionAfterTheSeasonFromTheOffice": 177,
    "testRetentionBoardRefreshesQuotesAfterUsingTheTag": 59,
    "testRetiredPlayersKeepTheClubFilterAndCareerLinks": 67,
    "testRosterTableListsEveryPlayerSortsAndOpensAPlayerFile": 71,
    "testRunningBackStudyShowsItsReadsBesideAnUnstudiedBack": 89,
    "testSavedCareerShelfShowsRecordAndReopens": 83,
    "testScheduleDeskArchiveRoutesOpenTheSamePlayoffGames": 51,
    "testScoutDraftBoardAndCompareProspects": 289,
    "testSeasonStatsTableSortsSwitchesGroupsAndOpensAPlayersSeasons": 80,
    "testSplitReturnDepthAndRestoreCoachAtCompactSize": 70,
    "testStaffLastGameAndPlayerNamesAreOneTapAway": 61,
    "testStaffTableOpensACoachFileAndAnAppointment": 91,
    "testStartACareerAndHireFromTheJobBoard": 137,
    "testSwitchToDarkAppearanceAndKeepItAfterRelaunch": 50,
    "testTeamLeadersOpenFromTheTeamTabAndSwitchToTheLeague": 27,
    "testTradeFindersPriceARivalPlayerAndShopOneOfOurs": 80,
    "testTransactionHistoryShowsTheSelectedSeason": 53,
    "testWeekOneGameFilmAndBoxScore": 100,
    "testWeeklyStarterInjuryOpensTheAffectedDepthChart": 14,
    "testWelcomeTourOnANewIPhoneThenHelpOpensTheScreenItNames": 130,
}


def shards(source: str) -> list[list[str]]:
    methods = re.findall(r"^\s*func (test\w+)\s*\(\s*\)", source, flags=re.MULTILINE)
    methods = [name for name in methods if not name.startswith("testTapThrough")]
    if len(methods) < len(SHARDS) or len(set(methods)) != len(methods):
        raise ValueError("Expected distinct normal CareerFlowTests methods for each shard")

    estimate = median(SECONDS.values())
    groups: list[list[str]] = [[] for _ in SHARDS]
    duration = [0.0 for _ in SHARDS]
    weighted = [(name, SECONDS.get(name, estimate)) for name in methods]
    for name, seconds in sorted(weighted, key=lambda item: (-item[1], item[0])):
        shard = min(range(len(groups)), key=duration.__getitem__)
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
            assignment = SHARDS.index(mode)
            print("\n".join(shards(source)[assignment]))
    except (KeyError, ValueError) as error:
        sys.exit(str(error))
