from pathlib import Path
import sys

def replace(body, before, after):
    assert body.count(before) == 1, before
    return body.replace(before, after)

root = Path(sys.argv[1])
career = root / "League/Career.swift"
passing = root / "Football/PassPlay.swift"
career_source = career.read_text()
career_source = replace(career_source,
 '            var match = try FootballGame(home: home.team, away: away.team, seed: random.next(),\n'
 '                                         playoff: week > 18, roof: StadiumRoof.of(club: fixture.home))',
 '            let fixtureSeed = random.next()\n'
 '            let fixtureRoof = StadiumRoof.of(club: fixture.home)\n'
 '            var match = try FootballGame(home: home.team, away: away.team, seed: fixtureSeed,\n'
 '                                         playoff: week > 18, roof: fixtureRoof)')
career_source = replace(career_source,
 '            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n',
 '            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n'
 '            SeasonPressureReplay.observe(game, home: home.team, away: away.team, seed: fixtureSeed, roof: fixtureRoof,\n'
 '                                               year: year, week: week, fixture: fixture.id)\n')
career.write_text(career_source)
pass_source = passing.read_text()
pass_source = replace(pass_source,
 '    public var pressureAction: PressureAction?\n',
 '    public var pressureAction: PressureAction?\n'
 '    var auditRecognitionAwareness: Double? = nil\n'
 '    var auditEscapeSpeed: Double? = nil\n'
 '    var auditRecognizedPressure: Bool? = nil\n')
pass_source = replace(pass_source,
 '        var pressureAction: PressureAction?\n',
 '        var pressureAction: PressureAction?\n'
 '        var auditAwareness: Double?, auditSpeed: Double?, auditRecognition: Bool?\n')
pass_source = replace(pass_source,
 '            play.pressureAction = pressureAction\n',
 '            play.pressureAction = pressureAction\n'
 '            play.auditRecognitionAwareness = auditAwareness\n'
 '            play.auditEscapeSpeed = auditSpeed\n'
 '            play.auditRecognizedPressure = auditRecognition\n')
pass_source = replace(pass_source,
 '            let recognition = chance(0.56 + (qb.skills.awareness - 65) * 0.0065',
 '            let shift = SeasonPressureReplay.awarenessShift\n'
 '            let awareness = shift == 0 ? qb.skills.awareness : min(100, max(0, qb.skills.awareness + shift))\n'
 '            let recognition = chance(0.56 + (awareness - 65) * 0.0065')
pass_source = replace(pass_source,
 '            let sawPressure = pressureRead < recognition\n',
 '            let sawPressure = pressureRead < recognition\n'
 '            var runner = qb\n'
 '            let speedShift = SeasonPressureReplay.speedShift\n'
 '            if speedShift != 0 { runner.skills.speed = min(100, max(0, qb.skills.speed + speedShift)) }\n'
 '            auditAwareness = awareness\n'
 '            auditSpeed = runner.skills.speed\n'
 '            auditRecognition = sawPressure\n')
pass_source = replace(pass_source,
 '                extra: extra, pressure: pressure, matchup: escapeMatchup, firstRusher: firstRusher)\n',
 '                extra: extra, pressure: pressure, matchup: escapeMatchup, firstRusher: firstRusher,\n'
 '                quarterbackSpeed: runner.skills.speed)\n')
pass_source = replace(pass_source,
 '            let tuck = chance(0.14 + (qb.skills.speed - 65) * 0.006',
 '            let tuck = chance(0.14 + (runner.skills.speed - 65) * 0.006')
pass_source = replace(pass_source,
 'path.clearsRush(qb: qb, sawPressure: sawPressure, draw: escape)',
 'path.clearsRush(qb: runner, sawPressure: sawPressure, draw: escape)')
pass_source = replace(pass_source,
 'if let chase = escapeChase(path) {',
 'if let chase = escapeChase(path, quarterback: runner) {')
pass_source = replace(pass_source,
 'func escapeChase(_ path: QuarterbackEscape) -> EscapePursuit? {',
 'func escapeChase(_ path: QuarterbackEscape, quarterback runner: Athlete) -> EscapePursuit? {')
pass_source = replace(pass_source,
 '                                        sawPressure: true, quarterback: qb, seed: seed)\n'
 '            let start = pressure + path.crossing\n'
 '            return EscapePursuit.chase(lane: path.lane, quarterback: qb,',
 '                                        sawPressure: true, quarterback: runner, seed: seed)\n'
 '            let start = pressure + path.crossing\n'
 '            return EscapePursuit.chase(lane: path.lane, quarterback: runner,')
passing.write_text(pass_source)

escape = root / "Football/QuarterbackEscape.swift"
body = replace(escape.read_text(),
 '         matchup: PassMatchup, firstRusher: Athlete?) {',
 '         matchup: PassMatchup, firstRusher: Athlete?, quarterbackSpeed: Double? = nil) {')
body = replace(body,'        let speed = matchup.quarterback.skills.speed',
                    '        let speed = quarterbackSpeed ?? matchup.quarterback.skills.speed')
escape.write_text(body)
