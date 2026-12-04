import XCTest

XCTMain([
    testCase([
        ("clock reflects time and score", ClockPlayCallingTests.testRunningClockReflectsTimeAndScore),
        ("clock continues through the end of a long gain", ClockPlayCallingTests.testClockKeepsRunningThroughTheEndOfAnExplosiveGain)
    ]),
    testCase([
        ("live fumbles retain spot, downs and credit", ContactFumbleTests.testLiveFumblesKeepPossessionSpotDownAndCreditsThroughTheBoxScore)
    ]),
    testCase([
        ("deep catches are helped less often", DeepCatchHelpTests.testHelpOnLiveCatchesFallsWithDepth)
    ]),
    testCase([
        ("tackles meet their first-pressure expectation", TacklePressureReferenceTests.testTacklesMatchTheFirstPressureReferenceOnComparableCalls)
    ]),
    testCase([
        ("free blitzer files unblocked expectation", UnblockedRushReferenceTests.testAFreeBlitzerFilesTheUnblockedExpectation),
        ("unblocked rushers meet first-pressure expectation", UnblockedRushReferenceTests.testUnblockedRushersMeetTheirOwnFirstPressureExpectation),
        ("three-step drops meet their first-pressure expectation", UnblockedRushReferenceTests.testThreeStepDropsMeetTheirOwnFirstPressureRate)
    ])
])
