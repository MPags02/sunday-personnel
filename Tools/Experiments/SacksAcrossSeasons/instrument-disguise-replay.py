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
 '            var match = try FootballGame(home: home.team, away: away.team,\n                                         seed: random.next(), playoff: week > 18)',
 '            let fixtureSeed = random.next()\n            var match = try FootballGame(home: home.team, away: away.team,\n                                         seed: fixtureSeed, playoff: week > 18)')
career_source = replace(career_source,
 '            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n',
 '            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n'
 '            SeasonDisguiseReplay.observe(game, home: home.team, away: away.team, seed: fixtureSeed,\n'
 '                                               week: week, fixture: fixture.id)\n')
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
 '            let recognition = chance(0.56 + (qb.skills.awareness - firstDisguise) * 0.0065',
 '            let recognitionDisguise = SeasonDisguiseReplay.relative ? firstDisguise : 65\n'
 '            let recognition = chance(0.56 + (qb.skills.awareness - recognitionDisguise) * 0.0065')
pass_source = replace(pass_source,
 '            let sawPressure = pressureRead < recognition\n',
 '            let sawPressure = pressureRead < recognition\n'
 '            auditAwareness = qb.skills.awareness\n'
 '            auditSpeed = qb.skills.speed\n'
 '            auditRecognition = sawPressure\n')
passing.write_text(pass_source)
