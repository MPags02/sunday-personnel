"""Print the CareerFlowTests methods assigned to the second hosted iPhone job."""
from pathlib import Path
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


def second_shard(source: str) -> list[str]:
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
    return sorted(groups[1])


if __name__ == "__main__":
    for method in second_shard(Path(sys.argv[1]).read_text()):
        print(method)
