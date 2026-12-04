import XCTest

XCTMain([
    testCase([
        ("holding uses the foul spot", KickReturnFoulTests.testHoldingWipesOutTheRunBeyondTheBlockAndUsesHalfTheDistance),
        ("coverage fouls preserve return credit", KickReturnFoulTests.testCoveragePersonalFoulPreservesReturnCreditAndUsesHalfTheDistance),
        ("placekick flags respect half distance", KickReturnFoulTests.testPlacekickFoulsMoveTheSnapAndRespectHalfDistance),
        ("punt net uses credited yards", KickReturnFoulTests.testPuntFieldPositionUsesTheEnforcedSpotAndNetUsesCreditedYards)
    ]),
    testCase([("clock and game accounting", FootballGameTests.testFullGameAccountingAndClockAcrossSeasons)]),
    testCase([("punt coverage credits on legal returns", PuntPursuitTests.testEveryReturnEndsWithACoverageTacklerTheSidelineOrATouchdown)]),
    testCase([
        ("a blocked punt has legal loose-ball outcomes", BlockedPuntTests.testEveryLooseBallIsSettledByThePlayersOnTheField),
        ("blocked punt and player credits survive", BlockedPuntTests.testBlockedPuntsCountAsPuntsAndCreditTheBlocker),
        ("a blocked punt can be returned for six", BlockedPuntTests.testAScoopAndScoreOnABlockedPunt)
    ])
])
