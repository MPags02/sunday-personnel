import Foundation

public enum PlayKind: String, Codable {
    case run, completion, incompletion, interception, sack, scramble, fumble, kneel
    case punt, fieldGoal, missedKick, offensivePenalty, defensivePenalty
}

public struct PlayEvent: Codable, Equatable, Identifiable {
    public var id: Int
    public var quarter, seconds, offenseID, down, toGo, spot: Int
    public var kind: PlayKind
    public var yards: Int
    public var passerID, carrierID, targetID, defenderID: Int?
    public var offensiveUnit: [Int] = []
    public var defensiveUnit: [Int] = []
    public var pass: PassEvidence?
    public var points = 0
    public var scoringTeam: Int?
    public var firstDown = false
    public var timeoutTeam: Int?
    public var detail = ""
}

public struct PlayerLine: Codable, Equatable {
    public var snaps = 0
    public var attempts = 0, completions = 0, passYards = 0, interceptions = 0, sacksTaken = 0, passTD = 0
    public var rushes = 0, rushYards = 0, rushTD = 0
    public var targets = 0, catches = 0, receivingYards = 0, receivingTD = 0
    public var defensiveSacks = 0, takeaways = 0, pressures = 0
    public var fieldGoals = 0, fieldGoalAttempts = 0
    public init() {}
}

public struct GameRecord: Codable, Equatable {
    public let homeID, awayID: Int
    public var homePoints = 0, awayPoints = 0
    public var events: [PlayEvent] = []
    public var players: [Int: PlayerLine] = [:]
    public var final = false

    mutating func append(_ event: PlayEvent) {
        events.append(event)
        if let scorer = event.scoringTeam {
            if scorer == homeID { homePoints += event.points } else { awayPoints += event.points }
        }
        for id in event.offensiveUnit + event.defensiveUnit { players[id, default: PlayerLine()].snaps += 1 }
        if let qb = event.passerID {
            switch event.kind {
            case .completion, .incompletion, .interception:
                players[qb, default: PlayerLine()].attempts += 1
                if event.kind == .completion {
                    players[qb, default: PlayerLine()].completions += 1
                    players[qb, default: PlayerLine()].passYards += event.yards
                    if event.points >= 6 { players[qb, default: PlayerLine()].passTD += 1 }
                }
                if event.kind == .interception { players[qb, default: PlayerLine()].interceptions += 1 }
            case .sack: players[qb, default: PlayerLine()].sacksTaken += 1
            default: break
            }
        }
        if let target = event.targetID {
            players[target, default: PlayerLine()].targets += 1
            if event.kind == .completion {
                players[target, default: PlayerLine()].catches += 1
                players[target, default: PlayerLine()].receivingYards += event.yards
                if event.points >= 6 { players[target, default: PlayerLine()].receivingTD += 1 }
            }
        }
        if let carrier = event.carrierID {
            switch event.kind {
            case .run, .scramble, .fumble, .kneel:
                players[carrier, default: PlayerLine()].rushes += 1
                players[carrier, default: PlayerLine()].rushYards += event.yards
                if event.points >= 6 { players[carrier, default: PlayerLine()].rushTD += 1 }
            case .fieldGoal, .missedKick:
                players[carrier, default: PlayerLine()].fieldGoalAttempts += 1
                if event.kind == .fieldGoal { players[carrier, default: PlayerLine()].fieldGoals += 1 }
            default: break
            }
        }
        if let defender = event.defenderID {
            if event.kind == .sack { players[defender, default: PlayerLine()].defensiveSacks += 1 }
            if [.interception,.fumble].contains(event.kind) { players[defender, default: PlayerLine()].takeaways += 1 }
            if event.pass?.pressured == true && event.kind != .interception {
                players[defender, default: PlayerLine()].pressures += 1
            }
        }
    }
}
