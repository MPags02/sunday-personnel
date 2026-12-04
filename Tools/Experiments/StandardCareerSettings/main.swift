import XCTest

XCTMain([
    testCase([
        ("new and legacy saves round-trip", CareerSettingsTests.testSettingsRoundTripAndLegacySavesUseStandard),
        ("presets build the same league", CareerSettingsTests.testFirstAppointmentUsesSameLeagueAndRandomStateForEveryPreset),
        ("only the human scouting range changes", CareerSettingsTests.testScoutingWidthChangesForTheHumanOnly),
        ("setting the owner's horizon and Sandbox affects the human", CareerSettingsTests.testOwnerReviewUsesTheHumanHorizonAndSandboxProtectsOnlyTheHuman)
    ])
])
