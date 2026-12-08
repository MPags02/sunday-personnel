import Foundation

/// A handoff the offense fumbles on its own at the mesh, before anyone touches the back (#379).
/// NFL 2021-24: about 0.9% of designed runs end in an unforced fumble, and the offense falls on about three in four,
/// since the ball is on the ground in its own backfield. The blocking, read and lane of the called run stand; the
/// carry ends at the exchange. Drawn from its own stream; a run with no such fumble is resolved exactly as before.
struct ExchangeFumble {
    let recovererID: Int
    let lost: Bool
    let yards: Int

    static func resolve(_ event: PlayEvent, group: Formation, spot: Int, seed: UInt64, rate clubRate: Double = 1) -> ExchangeFumble? {
        let back = group.back
        guard spot >= 3, event.carrierID == back.id, event.sneak == nil, event.receiverMotion?.handoff != true,
              event.chartedHandoff == true || event.readOption?.kept == false else { return nil }
        var draw = RandomSource(seed: seed ^ 0x2545f4914f6cdd1d)
        // Sure hands on both sides of the exchange make it rarer.
        let hands = (group.passer.skills.hands + back.skills.hands) / 2
        let rate = 0.0087 * min(1.6, max(0.5, 1 + (68 - hands) * 0.025))
        // The head coach's ball-security habits scale the club's chance on the same draw (#489).
        guard draw.unit() < rate * clubRate else { return nil }
        let lost = draw.unit() < 0.27
        let yards = -min(spot - 1, Int(draw.unit() * 4.5))
        let recoverer: Athlete
        if lost {
            // A front defender or linebacker gets to the ball in the backfield.
            let front = Array(group.defense.prefix(min(7, group.defense.count)))
            recoverer = front[min(front.count - 1, Int(draw.unit() * Double(front.count)))]
        } else if draw.unit() < 0.5 {
            recoverer = back
        } else {
            let nearby = [group.passer] + group.offense.filter { [.c, .og, .ot].contains($0.position) }
            recoverer = nearby[min(nearby.count - 1, Int(draw.unit() * Double(nearby.count)))]
        }
        return ExchangeFumble(recovererID: recoverer.id, lost: lost, yards: yards)
    }

    /// The carry as charted: the back's rush for the yards lost, the ball loose at the spot with no forcing defender.
    func apply(to event: inout PlayEvent, group: Formation) {
        let back = group.back
        let recoverer = (group.offense + group.defense).first { $0.id == recovererID }?.name ?? "The offense"
        event.kind = .run
        event.yards = yards
        event.tackle = nil
        event.runRead?.firstContact = nil
        event.runRead?.openStop = nil
        event.runRead?.fitTrack = nil
        event.contactFumble = ContactFumble(carrierID: back.id, forcedBy: nil, recoveredBy: recovererID, lost: lost,
                                            travel: 0, advance: lost ? 0 : nil)
        event.detail = "\(back.name) lost the handoff from \(group.passer.name) at the mesh. \(recoverer) recovered."
    }
}
