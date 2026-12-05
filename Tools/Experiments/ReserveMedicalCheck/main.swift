import XCTest

XCTMain([
    testCase([
        ("testEveryInjuryHasAKindAndTheRefactoredLengthsAreUnchanged", InjuryKindTests.testEveryInjuryHasAKindAndTheRefactoredLengthsAreUnchanged),
        ("testTheStaffRangeHoldsTheRealAbsenceAndASharperStaffNarrowsIt", InjuryKindTests.testTheStaffRangeHoldsTheRealAbsenceAndASharperStaffNarrowsIt),
        ("testTheGMSeesTheKindAndARangeThatCountsDownAndOldInjuriesStayExact", InjuryKindTests.testTheGMSeesTheKindAndARangeThatCountsDownAndOldInjuriesStayExact),
        ("testSimulatedInjuriesAreFiledWithAKindAndAnEstimate", InjuryKindTests.testSimulatedInjuriesAreFiledWithAKindAndAnEstimate)
    ]),
    testCase([
        ("testSpringRestoresTheManagedChartAfterIndividualDevelopmentAndRetirement", ReserveTests.testSpringRestoresTheManagedChartAfterIndividualDevelopmentAndRetirement),
        ("testBothReturnOrdersRestoreReceiversAcrossOldSavesAndGMDepthDecisions", ReserveTests.testBothReturnOrdersRestoreReceiversAcrossOldSavesAndGMDepthDecisions),
        ("testReleasingAnotherReceiverChangesBothThePreviewAndTheRestoredSlot", ReserveTests.testReleasingAnotherReceiverChangesBothThePreviewAndTheRestoredSlot),
        ("testDepthPromotionWhileStartingTackleIsOutSurvivesHisReturn", ReserveTests.testDepthPromotionWhileStartingTackleIsOutSurvivesHisReturn),
        ("testRecoveryFollowsACutPlayerThroughWaiversFreeAgencyAndThePracticeSquad", ReserveTests.testRecoveryFollowsACutPlayerThroughWaiversFreeAgencyAndThePracticeSquad),
        ("testPlacedPlayerKeepsHisMedicalEstimateAndSeparateFourGameWaitAfterReload", ReserveTests.testPlacedPlayerKeepsHisMedicalEstimateAndSeparateFourGameWaitAfterReload),
        ("testReserveSalaryCountsAndPlayerReturns", ReserveTests.testReserveSalaryCountsAndPlayerReturns),
        ("testClearedStarterCanReturnForAnotherPositionWithAnAtomicRelease", ReserveTests.testClearedStarterCanReturnForAnotherPositionWithAnAtomicRelease),
        ("testPracticePromotionAndWaiverSettlement", ReserveTests.testPracticePromotionAndWaiverSettlement),
        ("testRivalRestoresClearedKickerWhenHisVacatedRosterSpotWentToAnotherPosition", ReserveTests.testRivalRestoresClearedKickerWhenHisVacatedRosterSpotWentToAnotherPosition),
        ("testIRUsesPlayedClubGamesAndPersistsReturnLimits", ReserveTests.testIRUsesPlayedClubGamesAndPersistsReturnLimits),
        ("testPlayoffByeCountsAndAddsTwoReturnDesignations", ReserveTests.testPlayoffByeCountsAndAddsTwoReturnDesignations),
        ("testCutdownDesignationsUseTwoOfTheEightReturns", ReserveTests.testCutdownDesignationsUseTwoOfTheEightReturns),
        ("testRivalPlacesALongInjuryEvenWhenTheStartersAreHealthy", ReserveTests.testRivalPlacesALongInjuryEvenWhenTheStartersAreHealthy),
        ("testRivalPlacesAFourGameForecastEvenIfTheInjuryWillHealSooner", ReserveTests.testRivalPlacesAFourGameForecastEvenIfTheInjuryWillHealSooner),
        ("testRivalSearchesForAnInjuryReplacementWithoutAHumanBid", ReserveTests.testRivalSearchesForAnInjuryReplacementWithoutAHumanBid)
    ]),
])
