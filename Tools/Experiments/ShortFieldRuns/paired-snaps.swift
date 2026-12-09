import Foundation

struct RunTrace: Encodable {
    let path: String
    var fittedDepth, contactDepth: Double?
    var escaped, supportFirst: Bool?
    var projected, jointFinish: Double?
}

enum ShortFieldSnapProbe {
    static var trace: RunTrace?
    static var call: SnapCall?
}

struct SnapInput: Encodable {
    let pair, spot, down, toGo, repetition: Int
}

struct SnapCall: Encodable {
    let offense, defense: [Int]
    let attack, concept, track, runType: String?
    let carrier: Int?
    let pinched, optionKeep, jet, safetyDown: Bool?

    init(_ event: PlayEvent, safetyDown: Bool? = nil) {
        offense = event.offensiveUnit
        defense = event.defensiveUnit
        attack = event.attack?.rawValue
        concept = event.handoffConcept?.rawValue
        track = event.shortYardage?.track?.rawValue
        runType = event.rushingType?.rawValue
        carrier = event.carrierID
        pinched = event.shortYardage?.pinched
        optionKeep = event.readOption?.kept
        jet = event.receiverMotion?.handoff
        self.safetyDown = safetyDown
    }
}

struct SnapResult: Encodable {
    let input: SnapInput
    let call: SnapCall
    let kind, runType: String?
    let yards: Int
    let score, fumble: Bool
    let firstContact, finisher: Int?
    let trace: RunTrace?

    init(input: SnapInput, event: PlayEvent) {
        self.input = input
        call = ShortFieldSnapProbe.call ?? SnapCall(event)
        kind = event.kind.rawValue
        runType = event.rushingType?.rawValue
        yards = event.yards
        score = event.rushingType != nil && event.points >= 6 && event.scoringTeam == event.offenseID
            && event.contactFumble == nil
        fumble = event.contactFumble?.lost == true || event.kind == .fumble
        firstContact = event.runRead?.firstContact?.defenderID
        finisher = event.tackle?.playerID
        trace = ShortFieldSnapProbe.trace
    }
}

@main
enum PairedGoalLineSnaps {
    static func main() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let careers = [386021, 386047, 386073].map { Career(seed: UInt64($0)) }
        let matchups = [(19, 3), (3, 19), (11, 24), (24, 11), (4, 27), (27, 4)]
        let distances: [(down: Int, toGo: Int?)] = [(1, nil), (2, nil), (3, nil), (2, 3), (3, 2)]
        let spots = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 14, 17]
        let repetitions = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 96
        precondition((1...1_000).contains(repetitions))
        for (pair, matchup) in matchups.enumerated() {
            let clubs = careers[pair / 2].clubs
            for spot in spots {
                for setting in distances {
                    let toGo = setting.toGo ?? spot
                    if setting.toGo != nil && toGo >= spot { continue }
                    for repetition in 1...repetitions {
                        let seed = UInt64(repetition + 179 * pair) &* 0x9e37_79b9_7f4a_7c15
                        var game = try FootballGame(home: clubs[matchup.0], away: clubs[matchup.1], seed: seed,
                            regulationQuarter: 2, seconds: 570, homeDriveAt: 100 - spot,
                            homeTimeouts: 3, homeDown: setting.down, yardsToGo: toGo)
                        ShortFieldSnapProbe.trace = nil
                        ShortFieldSnapProbe.call = nil
                        guard let event = game.advance(), event.spot == 100 - spot else {
                            fatalError("The fixture did not advance its specified snap")
                        }
                        let input = SnapInput(pair: pair, spot: spot, down: setting.down, toGo: toGo,
                                              repetition: repetition)
                        print(String(decoding: try encoder.encode(SnapResult(input: input, event: event)), as: UTF8.self))
                    }
                }
            }
        }
    }
}
