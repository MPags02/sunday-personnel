import Foundation

/// A defender arriving after control is established receives no sack credit.
public struct SackFinish: Codable, Equatable {
    public let firstID: Int
    public let sharedID: Int?
    /// A second rusher may help stop the passer without earning half of the sack.
    public var tackleAssistID: Int? = nil
    public let firstContact: Double
    public let sharedContact: Double?
    public let securedAt: Double

    struct Approach {
        let player: Athlete
        let contact: Double
    }

    static func resolve(quarterback: Athlete, rushers: [Approach], seed: UInt64) -> Self? {
        let arrivals = rushers.sorted { $0.contact == $1.contact ? $0.player.id < $1.player.id : $0.contact < $1.contact }
        guard let first = arrivals.first else { return nil }
        var balance = RandomSource(seed: seed ^ 0x35ba594dd78291a4)
        // The first defender has to stop the QB's body. A stronger passer can stay on his feet longer.
        let leverage = (quarterback.skills.power - first.player.skills.power) / 100
        let wrapTime = min(0.46, max(0.14, 0.31 + leverage * 0.25 + (balance.unit() - 0.5) * 0.18))
        let alone = first.contact + wrapTime
        for rush in arrivals.dropFirst() where rush.player.id != first.player.id {
            // Each must plant and load the tackle. A late hand on a secured passer does no work.
            let grip = max(0.04, 0.08 + (quarterback.skills.power - rush.player.skills.technique) * 0.0014)
            let loaded = rush.contact + grip
            guard loaded < alone else { continue }
            let force = min(1.65, max(0.65, 1 + (rush.player.skills.power - first.player.skills.power) * 0.011))
            let jointWork = (alone - loaded) / (1 + force)
            let secured = loaded + jointWork
            let partnerShare = jointWork * force / wrapTime
            // A small assist can shorten the finish without sharing equal responsibility for the sack.
            let shared = partnerShare >= 0.30
            return Self(firstID: first.player.id, sharedID: shared ? rush.player.id : nil, tackleAssistID: rush.player.id, firstContact: first.contact,
                        sharedContact: shared ? rush.contact : nil, securedAt: secured)
        }
        return Self(firstID: first.player.id, sharedID: nil, firstContact: first.contact, sharedContact: nil, securedAt: alone)
    }
}

extension SackFinish {
    /// The ball is dead where the passer went down: the set point the rush ran to.
    /// `field` is the distance from the offense's own goal line. A stop short of that
    /// line keeps the ball in the field instead of rounding into a safety.
    static func yards(depth: Double, field: Int) -> Int {
        let loss = -Int(depth.rounded())
        guard depth < Double(field) else { return loss }
        return max(1 - field, loss)
    }
}
