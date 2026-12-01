// swiftc -O -I MODULES ObserveReturnMarket.swift PersonnelCore.lib -o compare.exe
// compare.exe CAREER_FOLDER UUID [FREE_AGENT_ID] [SCRATCH_FOLDER] [--signed SIXTH_ROUND_CAREER_FOLDER]
// Compare a saved open market with a same-player return-film counterfactual.
import Foundation
@testable import PersonnelCore

func ordinaryReturns(_ original: PlayerLine) -> PlayerLine {
    var line = original
    guard var split = line.returnBreakdown else { return line }
    let realYards = split.kickoffs.yards + split.punts.yards
    let realScores = split.kickoffs.touchdowns + split.punts.touchdowns
    // Hold carries, coverage stops, muffs, snaps and scrimmage tape fixed.
    split.kickoffs.yards = split.kickoffs.attempts * 18
    split.punts.yards = split.punts.attempts * 4
    split.kickoffs.touchdowns = 0
    split.punts.touchdowns = 0
    if let yards = line.returnYards { line.returnYards = yards - realYards + split.kickoffs.yards + split.punts.yards }
    if let scores = line.returnTD { line.returnTD = scores - realScores }
    line.returnBreakdown = split
    return line
}

func replacingReturnFilm(in source: Career, player: Int) -> Career {
    var changed = source
    changed.statistics[player] = source.statistics[player].map(ordinaryReturns)
    changed.market?.lastSeason[player] = source.market?.lastSeason[player].map(ordinaryReturns)
    if let seasons = source.playerHistory?[player] {
        changed.playerHistory?[player] = seasons.map { season in
            PlayerSeason(year: season.year, club: season.club, line: ordinaryReturns(season.line),
                         name: season.name, position: season.position, grade: season.grade,
                         abilityOnFilm: season.abilityOnFilm, splits: season.splits?.mapValues(ordinaryReturns),
                         development: season.development)
        }
    }
    return changed
}

func rankChanges(in source: Career, candidate: Athlete, changed: Career) -> (clubs: Int, agents: Int, camp: Int) {
    var clubs = 0, agents = 0, camp = 0
    for club in source.clubs {
        if source.evaluation(of: candidate, for: club.id).estimate != changed.evaluation(of: candidate, for: club.id).estimate { clubs += 1 }
        if source.agentEvaluation(of: candidate, for: club.id).estimate != changed.agentEvaluation(of: candidate, for: club.id).estimate { agents += 1 }
        #if RETURN_MARKET
        let first = source.campRecruitingGrade(candidate, for: club, ledger: source.market!)
        let second = changed.campRecruitingGrade(candidate, for: club, ledger: changed.market!)
        #else
        let first = CampDepth.recruitingGrade(candidate, for: club, camp: nil, lastSeason: source.recentContractFilm(candidate.id))
        let second = CampDepth.recruitingGrade(candidate, for: club, camp: nil, lastSeason: changed.recentContractFilm(candidate.id))
        #endif
        if first != second { camp += 1 }
    }
    return (clubs, agents, camp)
}

var args = CommandLine.arguments
var settlement: Career?
if let i = args.firstIndex(of: "--signed") {
    let directory = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    settlement = try CareerDisk(directory: directory).load(UUID(uuidString: args[2])!)
    args.removeSubrange(i...i + 1)
}
let source = CareerDisk(directory: URL(fileURLWithPath: args[1], isDirectory: true))
let original = try source.load(UUID(uuidString: args[2])!)
let playerID = args.count > 3 ? Int(args[3])! : 1510
let clubID = original.userClub!
let market = original.market!
precondition(market.phase == .freeAgency)
let player = market.freeAgents.first { $0.id == playerID }!
let changed = replacingReturnFilm(in: original, player: player.id)
for (label, sample) in [("actual", original), ("paired", changed)] {
    let film = sample.recentContractFilm(player.id)
    let club = sample.evaluation(of: player, for: clubID)
    let agent = sample.agentEvaluation(of: player, for: clubID)
    print(label, player.name, film.specialTeamsReturnSummary ?? "No classified return",
          "role:", club.job, "club:", club.estimate, "agent:", agent.estimate,
          "grade:", club.projectedGrade, "catch production:", film.catches, film.receivingYards)
    if args.count > 4 {
        let root = URL(fileURLWithPath: args[4], isDirectory: true).appendingPathComponent(label, isDirectory: true)
        precondition(!FileManager.default.fileExists(atPath: root.path), "Use a new scratch destination")
        let out = CareerDisk(directory: root)
        try out.save(sample)
    }
}
let changes = rankChanges(in: original, candidate: player, changed: changed)
print("named comparison across", original.clubs.count, "clubs; changed club valuations, agent valuations, camp grades:", changes)
var athletes = 0, observations = 0, clubDifferences = 0, agentDifferences = 0, campDifferences = 0
for freeAgent in market.freeAgents {
    let film = original.recentContractFilm(freeAgent.id)
    guard let split = film.returnBreakdown, split.kickoffs.attempts + split.punts.attempts >= 5,
          ordinaryReturns(film) != film else { continue }
    let other = replacingReturnFilm(in: original, player: freeAgent.id)
    let comparison = rankChanges(in: original, candidate: freeAgent, changed: other)
    if let signing = settlement?.market?.signings?[freeAgent.id] {
        let high = original.evaluation(of: freeAgent, for: signing.club)
        let low = other.evaluation(of: freeAgent, for: signing.club)
        if high.estimate != low.estimate {
            print("funded buyer:", freeAgent.id, freeAgent.name, original.clubs[signing.club].name,
                  "actual/paired estimate", high.estimate, low.estimate, "real deal",
                  signing.terms.originalAnnual, "x", signing.terms.years, "guarantee", signing.terms.guaranteed)
        }
    }
    athletes += 1
    observations += original.clubs.count
    clubDifferences += comparison.clubs
    agentDifferences += comparison.agents
    campDifferences += comparison.camp
}
print("pool with 5+ typed returns:", athletes, "club-player pairs:", observations,
      "changed club/agent/camp:", clubDifferences, agentDifferences, campDifferences)

// Forecast each club's on-field choice if it appended the free agent to the
// spring roster now. Camp, fresh injuries and weekly play counts can change it.
for duty in [ReturnDuty.kickoff, .punt] {
    var switches = 0
    for club in original.clubs {
        var signed = club
        signed.players.append(player)
        let existing = try AvailableRoster(club).returner(for: duty)
        let selected = try AvailableRoster(signed).returner(for: duty)
        let portfolio = original.recentContractFilm(existing.id)
        let changes = selected.id == player.id
        if changes { switches += 1 }
        let here = original.evaluation(of: player, for: club.id)
        let paired = changed.evaluation(of: player, for: club.id)
        #if RETURN_MARKET
        let offered = here.roleIncludingReturns
        #else
        let offered = here.job
        #endif
        print("spring choice:", duty, club.name, changes ? "switch" : "keep", existing.name,
              portfolio.specialTeamsReturnSummary ?? "no typed returns",
              "->", selected.name, "actual/paired pay", here.estimate, paired.estimate, "offered role", offered)
    }
    print("spring new principal returner:", duty, switches, "of", original.clubs.count)
}
