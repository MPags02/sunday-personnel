import Foundation

/// Each club's home stadium is fixed: a dome or an open-air bowl (#438). There is no weekly weather yet,
/// so an open-air game carries the season's ordinary wind, cold and rain as one average.
public enum StadiumRoof: String, Codable, Equatable {
    case dome = "Dome"
    case openAir = "Open air"

    /// NFL 2021-24: about three in ten regular-season games were played indoors. These clubs play under a roof.
    static let domeClubs: Set<Int> = [1, 3, 8, 11, 12, 13, 15, 22, 25, 31]

    public static func of(club id: Int) -> StadiumRoof { domeClubs.contains(id) ? .dome : .openAir }

    /// The share of league games played indoors. The open-air effects are set so the league average stays where it was.
    static var domeShare: Double { Double(domeClubs.count) / 32 }

    /// How much a placekick's aim gains or loses on the logistic scale. NFL 2021-24: 40-49 yard kicks were
    /// made 83% of the time indoors and 76% outdoors, extra points about 96% and 93%.
    var kickAim: Double {
        let gap = 0.43
        return self == .dome ? gap * (1 - Self.domeShare) : -gap * Self.domeShare
    }

    /// How much a thrown ball's direction wanders, relative to the league's usual. Wind moves a ball in flight,
    /// so the loss grows with throw length. NFL 2021-24: completion 60.8% indoors and 59.7% outdoors.
    var throwScatter: Double {
        let gap = 0.14
        return self == .dome ? 1 - gap * (1 - Self.domeShare) : 1 + gap * Self.domeShare
    }

    public var label: String { self == .dome ? "Dome" : "Open air" }
}

extension ClubIdentity {
    public var roof: StadiumRoof { StadiumRoof.of(club: id) }
}
