import XCTest

XCTMain([
    testCase([
        ("blocked punts still file the blocker and the loose ball", BlockedPuntTests.testBlockedPuntsCountAsPuntsAndCreditTheBlocker)
    ]),
    testCase([
        ("newly assigned assists leave the play outcome alone", RunArrivalAssistTests.testCreditingAnArrivingDefenderChangesNoPlay),
        ("assists reach the box score", RunArrivalAssistTests.testEveryCreditedAssistReachesTheBoxScore)
    ]),
    testCase([
        ("inside-field runs credit their actual finisher", RunFinisherTests.testEveryRunStoppedInTheFieldNamesItsTacklerAndTheSecondaryFinishesLongRuns)
    ]),
    testCase([
        ("independent breakaway pursuit and second-effort stops", BreakawayPursuitTests.testAnIndependentDefenderCanEndABreakawayAfterHeShedsTheOutsideBlock),
        ("open-run credit and old film", BreakawayPursuitTests.testAFilingDistinguishesAForcedBoundaryFromAFreeExitAndAnEarlierMiss)
    ]),
    testCase([
        ("the charted interception return reconciles", FieldInterceptionReturnTests.testFieldReturnsStartAtTheCatchAndEndWithAnActualPursuerTheSidelineOrAScore),
        ("receiver leverage still matters", FieldInterceptionReturnTests.testTheReceiversSpotAndStrideAtThePickDecideTheReturn),
        ("a fast receiver makes the only stop after a miss", FieldInterceptionReturnTests.testAFastReceiverCanMissAndRecoverForTheOnlyStopOnAnInterception),
        ("a missed chaser must wait and reach again", FieldInterceptionReturnTests.testAChaserHasToGatherAndReachAgainAfterMissing),
        ("interceptor and pursuer speed still matter", FieldInterceptionReturnTests.testTheInterceptorsSpeedAndThePursuersSpeedChangeTheSameReturn)
    ]),
    testCase([
        ("the coverage player or punter can stop the return", PuntPursuitTests.testNextCoverPlayerOrPunterCanFinishTheReturnBeforeTheSidelineOrGoal),
        ("a fast gunner can catch the runner again", PuntPursuitTests.testAQuickGunnerCanRecoverAndCatchTheRunnerBeforeTheNextStop),
        ("punt tackles, film, saves and statistics reconcile", PuntPursuitTests.testEveryReturnEndsWithACoverageTacklerTheSidelineOrATouchdown)
    ]),
    testCase([
        ("tackle pressure matches the existing reference", TacklePressureReferenceTests.testTacklesMatchTheFirstPressureReferenceOnComparableCalls)
    ]),
    testCase([
        ("unblocked pressure matches the existing reference", UnblockedRushReferenceTests.testUnblockedRushersMeetTheirOwnFirstPressureExpectation),
        ("three-step pressure matches the existing reference", UnblockedRushReferenceTests.testThreeStepDropsMeetTheirOwnFirstPressureRate)
    ])
])
