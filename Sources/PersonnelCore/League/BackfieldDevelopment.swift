import Foundation

/// A runner's physical peak varies by athlete. His vision, ball skills and learned reads
/// still develop through his own practice and assignments.
struct BackfieldDevelopment {
    let physicalLoss: Double

    init(_ player: Athlete) {
        // A separate draw gives the athlete one physical profile across clubs and saved seasons.
        let identity = player.name.utf8.reduce(UInt64(bitPattern: Int64(player.id)) ^ 0x620cc87f) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        var traits = RandomSource(seed: identity)
        let peak = 25.0 + 5 * pow(traits.unit(), 1.8)
        let pace = 0.45 + 0.65 * traits.unit()
        let years = max(0, Double(player.age) - peak)
        physicalLoss = min(7.5, years * pace) * (player.weeksOut > 0 ? 1.12 : 1)
    }
}
