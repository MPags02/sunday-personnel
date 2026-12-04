import XCTest

XCTMain([
    testCase([
        ("cash and cap reconcile on older contracts and saves", ContractRestructureTests.testConversionPreservesCashAndTotalCapAndSurvivesSaving),
        ("weekly pay and rollover stay consistent", ContractRestructureTests.testMidseasonConversionRetainsPaidSalaryAndCarriesUnspentRoom),
        ("the paying club keeps the conversion charge", ContractRestructureTests.testTradeAndReleaseAccelerateOnlyThePayingClubsRemainingBonus),
        ("existing signing bonuses and new conversions reconcile with posted dead cap", ContractRestructureTests.testConvertingSalaryKeepsExistingSigningBonusesAndQuotesTheirReleaseCharges),
        ("later cap limits still apply", ContractRestructureTests.testRejectsFutureCapShortfallWithoutMutatingTheCareer)
    ]),
    testCase([
        ("an unpaid signing bonus is accelerated once", SigningBonusTests.testMultiYearGuaranteeIsPartlyABonusChargedEvenlyAndSpedUpByARelease),
        ("single-year and long terms keep their limits", SigningBonusTests.testOneYearDealsAndLongTermsKeepTheirLimits),
        ("past pay and legacy deals retain their history", SigningBonusTests.testWeeklyPayChargesTheSeasonsShareAndOlderDealsLoadWithoutABonus),
        ("an agreed extension charges its bonus now", SigningBonusTests.testReleasingAnAgreedExtensionChargesItsBonusNow)
    ]),
    testCase([
        ("a midseason trade or release preserves paid weeks", ActiveSalaryTests.testTradeAndReleaseLeaveEarnedWeeksWithEachEmployer),
        ("reopening does not refund completed salary", ActiveSalaryTests.testLastWeekLegacyCutKeepsBookedRoomAndReopeningCannotRepeatIt)
    ]),
])
