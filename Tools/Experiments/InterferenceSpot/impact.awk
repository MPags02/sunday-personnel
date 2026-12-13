/^struct CalendarResult: Encodable \{/ {
    print "struct FinalGame: Encodable {"
    print "    let fixture, home, away, homePoints, awayPoints, passAttempts, sacks, interceptions: Int"
    print "    let interference, firstDowns, yards, otherLiveFouls: Int"
    print "}"
    print
    print "    var finals: [FinalGame] = []"
    next
}
/^[[:space:]]*report.games \+= 1$/ {
    print "        report.finals.append(FinalGame(fixture: fixture.id, home: fixture.home, away: fixture.away,"
    print "            homePoints: game.homePoints, awayPoints: game.awayPoints,"
    print "            passAttempts: game.players.values.reduce(0) { $0 + $1.attempts },"
    print "            sacks: game.events.filter { $0.kind == .sack }.count,"
    print "            interceptions: game.events.filter { $0.kind == .interception }.count,"
    print "            interference: penalties.count, firstDowns: penalties.filter(\\.firstDown).count,"
    print "            yards: penalties.reduce(0) { $0 + $1.yards },"
    print "            otherLiveFouls: game.events.filter { $0.defensiveFoul?.declined == false }.count))"
    print
    next
}
{print}
