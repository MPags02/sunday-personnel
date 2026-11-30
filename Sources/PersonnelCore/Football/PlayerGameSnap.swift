import Foundation

/// A touchdown and the following untimed try are distinct snaps, even for a player on both units.
public struct PlayerGameSnap: Identifiable {
    public let play: PlayEvent
    public let conversion: TrySnap?
    public var id: String {
        guard let conversion else { return String(play.id) }
        return "\(play.id)-" + (conversion.kicked ? "pat" : "two")
    }

    public var clock: String {
        guard conversion != nil else { return play.filmClock }
        let period = play.quarter > 4 ? "OT\(play.quarter - 4)" : "Q\(play.quarter)"
        guard let t = play.scoringSeconds else { return period + " · Untimed try" }
        return String(format: "%@ %d:%02d", period, t / 60, t % 60)
    }

    public struct TrySnap {
        public let tryingClub, participantClub: Int
        public let kicked: Bool
        public let result, role: String
    }
}

public extension GameRecord {
    func snaps(for player: Int) -> [PlayerGameSnap] {
        var snaps: [PlayerGameSnap] = []
        for play in events {
            if play.offensiveUnit.contains(player) || play.defensiveUnit.contains(player) {
                snaps.append(PlayerGameSnap(play: play, conversion: nil))
            }
            guard let club = play.scoringTeam else { continue }
            let role: String
            if let unit = play.scrimmageTry {
                if player == play.defensiveTryReturn?.returnerID { role = "Returned interception for 2" }
                else if player == unit.interceptedBy { role = "Intercepted try" }
                else if player == unit.passWindow?.rusherID { role = unit.passWindow?.result == .sacked ? "Sacked quarterback on try" : "Pressured the try" }
                else if player == unit.passWindow?.defenderID { role = unit.passWindow?.result == .stopped ? "Stopped catch short" : "In coverage on try" }
                else if player == unit.passerID { role = "Quarterback" }
                else if player == unit.finisherID { role = unit.passerID == nil ? "Ball carrier" : "Target" }
                else if unit.offense.contains(player) { role = "Try offense" }
                else if unit.defense.contains(player) { role = "Try defense" }
                else { continue }
            } else if play.extraPointKickerID != nil, let unit = play.extraPointPersonnel {
                if player == play.defensiveTryReturn?.returnerID {
                    role = player == play.tryBlockerID ? "Blocked and returned for 2" : "Returned block for 2"
                } else if player == play.tryBlockerID { role = "Blocked extra point" }
                else if let slot = unit.kicking.firstIndex(of: player) {
                    switch slot {
                    case 0: role = "Kicker"
                    case 1: role = "Holder"
                    case 2: role = "Long snapper"
                    default: role = "Kick protection"
                    }
                } else if unit.rushing.contains(player) { role = "Kick rush" }
                else { continue }
            } else { continue }
            let kicked = play.extraPointKickerID != nil
            let result = play.conversionSummary ?? (kicked ? "Extra point missed" : "Two-point try failed")
            let tryingUnit = play.scrimmageTry?.offense ?? play.extraPointPersonnel?.kicking ?? []
            let participantClub = tryingUnit.contains(player) ? club : (club == homeID ? awayID : homeID)
            let conversion = PlayerGameSnap.TrySnap(tryingClub: club, participantClub: participantClub,
                                                    kicked: kicked, result: result, role: role)
            snaps.append(PlayerGameSnap(play: play, conversion: conversion))
        }
        return snaps
    }
}
