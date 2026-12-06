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
 '            try SeasonSackIntervention.observe(game, home: home.team, away: away.team, seed: fixtureSeed,\n'
 '                                               year: year, week: week, fixture: fixture.id)\n')
career.write_text(career_source)
pass_source = passing.read_text()
pass_source = replace(pass_source,
 'let firstRelease = releaseTime(qb, window: window, disguise: disguise(matchup, deep: deep))',
 'let firstRelease = releaseTime(qb, window: window, disguise: disguise(matchup, deep: deep)) + SeasonSackIntervention.releaseShift')
pass_source = replace(pass_source,
 '            guard let rusher else { return lastStep(lane: lane, unblocked: unblocked, quarterback: qb) }\n'
 '            return RushApproach.time(toCover: 2.5, from: entrySpeed(rusher, clock: clock), rusher)',
 '            let modeled = rusher.map { RushApproach.time(toCover: 2.5, from: entrySpeed($0, clock: clock), $0) }\n'
 '                ?? lastStep(lane: lane, unblocked: unblocked, quarterback: qb)\n'
 '            return SeasonSackIntervention.shiftedContact(modeled, freeAt: 0)')
pass_source = replace(pass_source,
 '                guard let pocket else { return (.init(player: rusher, contact: start + step), step, entry) }\n'
 '                let contact = pocket.contact(lane: lane, threat: start) { RushApproach.covered($0, from: entry, rusher) }\n'
 '                return (.init(player: rusher, contact: contact), contact - start, entry)',
 '                guard let pocket else {\n'
 '                    if SeasonSackIntervention.contactShift == 0 { return (.init(player: rusher, contact: start + step), step, entry) }\n                    let contact = SeasonSackIntervention.shiftedContact(start + step, freeAt: start)\n'
 '                    return (.init(player: rusher, contact: contact), contact - start, entry)\n'
 '                }\n'
 '                let modeled = pocket.contact(lane: lane, threat: start) { RushApproach.covered($0, from: entry, rusher) }\n'
 '                let contact = SeasonSackIntervention.shiftedContact(modeled, freeAt: start)\n'
 '                return (.init(player: rusher, contact: contact), contact - start, entry)')
passing.write_text(pass_source)
