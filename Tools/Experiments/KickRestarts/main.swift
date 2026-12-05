import XCTest

XCTMain([
    testCase([
        ("a dead-ball flag still lets the offense kick after the spike", FieldGoalClockTests.testSpikeKeepsTheKickAndCountsAsAnUntargetedPassAttempt)
    ]),
    testCase([
        ("safety restarts reconcile the enforced spot and return statistics", SafetyKickTests.testSafetyKickUsesTheScoredOnClubAndFilesTheReceivingSpot),
        ("a last-down safety still ends regulation", SafetyKickTests.testOrdinarySackSafetyOnTheLastDownEndsRegulation)
    ]),
    testCase([
        ("holding uses its foul spot", KickReturnFoulTests.testHoldingWipesOutTheRunBeyondTheBlockAndUsesHalfTheDistance),
        ("coverage fouls preserve the return credit", KickReturnFoulTests.testCoveragePersonalFoulPreservesReturnCreditAndUsesHalfTheDistance),
        ("kick fouls move the snap", KickReturnFoulTests.testPlacekickFoulsMoveTheSnapAndRespectHalfDistance),
        ("punt coverage and field position reconcile", KickReturnFoulTests.testPuntFieldPositionUsesTheEnforcedSpotAndNetUsesCreditedYards)
    ]),
    testCase([
        ("the existing deep catch help sample", DeepCatchHelpTests.testHelpOnLiveCatchesFallsWithDepth)
    ]),
    testCase([
        ("the existing tackle pressure sample", TacklePressureReferenceTests.testTacklesMatchTheFirstPressureReferenceOnComparableCalls)
    ]),
    testCase([
        ("the existing unblocked pressure sample", UnblockedRushReferenceTests.testUnblockedRushersMeetTheirOwnFirstPressureExpectation),
        ("the existing three-step pressure sample", UnblockedRushReferenceTests.testThreeStepDropsMeetTheirOwnFirstPressureRate)
    ]),
])
