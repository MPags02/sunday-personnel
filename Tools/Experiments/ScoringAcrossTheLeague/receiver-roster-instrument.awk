BEGIN {
    after["        calendarEvents = nil"] = "week start"
    after["        settleWaivers()"] = "waivers"
    after["        let practice = openingPracticeRecruitment ? try fillRivalPracticeSquads() : []"] = "practice recruitment"
    after["        let rivalVacancy = try prepareRivalRosters()"] = "reserve review"
    after["        if week == 1 { reviewRivalVeteranExtensions() }"] = "contract extensions"
    after["        if week.isMultiple(of: 2) && week <= 9 { runTradeDesk() }"] = "trade desk"
    after["        if rivalVacancy || dueForUpgradeReview || market?.offers.isEmpty == false { try resolveMarketRound(settlingWaivers: false) }"] = "market"
    after["        try finishPracticeInvitations(practice)"] = "practice invitations"
    after["        reviewRivalQuarterbackRooms()"] = "before kickoff"
    after["        updateAvailability(injuries)"] = "postgame availability"
}

/^    private mutating func playWeek\(\) throws \{/ { inside = 1 }
/^    mutating func recoverMedicalTime\(/ { inside = 0 }

{
    if (inside && $0 == "        week += 1") {
        print "        ReceiverRosterAudit.record(self, \"week end\")"
        week_end++
    }
    print
    if (inside && $0 in after) {
        printf "        ReceiverRosterAudit.record(self, \"%s\")\n", after[$0]
        seen[$0]++
    }
    if (inside && $0 == "            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)") {
        print "            ReceiverRosterAudit.recordGame(fixture, home: home.team, away: away.team, final: game)"
        game_hook++
    }
}

END {
    for (anchor in after) {
        if (seen[anchor] != 1) {
            print "Expected a single receiver trace hook for " anchor > "/dev/stderr"
            exit 1
        }
    }
    if (week_end != 1 || game_hook != 1) {
        print "Missing receiver trace week-end or scheduled-game hook" > "/dev/stderr"
        exit 1
    }
}
