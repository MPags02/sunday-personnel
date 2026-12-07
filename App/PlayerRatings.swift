import SwiftUI

/// One skill on a player file: a known rating, or the low and high ends of the club's read (#285).
struct SkillReading: Identifiable {
    let id: Int
    let label: String
    let low, high: Int
    var known: Bool { low == high }
    var text: String { known ? String(low) : "\(low)–\(high)" }
}

extension Career {
    /// A player's skills as the observing club may see them. Its own roster is exact. Anyone else is the staff's
    /// read of each skill, widened by the margin of that read, the same evidence as the overall on his card.
    func skillReadings(for player: Athlete, observer: Int) -> [SkillReading] {
        let own = playerAffiliation(player.id).club == observer
        let report = proScoutingReport(for: player, observer: observer)
        let margin = own ? 0 : report.skillMargin
        let narrowed = margin > 0 ? closerLookMargins(for: player, observer: observer, report: report) : [:]
        let read = own ? player.skills : staffSkills(of: player, for: observer)
        return PersonnelSkill.report(at: player.position).map { skill, label in
            let value = read[keyPath: skill.key], spread = min(margin, narrowed[skill] ?? margin)
            return SkillReading(id: skill.rawValue, label: label, low: Int(max(25, value - spread).rounded()),
                                high: Int(min(99, value + spread).rounded()))
        }
    }
}

/// The ratings behind a player's overall, each with a bar on the 25 to 99 scale. A known rating is a solid
/// bar. A read is a lighter band from its low end to its high end, and the numbers say the same thing.
struct PlayerRatingsSection: View {
    let readings: [SkillReading]
    /// A line under a rating, by skill id. A quarterback's mobility is his rushing rating, which stays out of
    /// his overall (#248), and the file says so on that row.
    var notes: [Int: String] = [:]
    /// The rating his last season review saw rise (true) or fall (false), by skill id (#486).
    var changes: [Int: Bool] = [:]

    var body: some View {
        Section(readings.allSatisfy(\.known) ? "Ratings" : "Ratings · staff read") {
            ForEach(readings) {
                row($0, note: notes[$0.id], rose: changes[$0.id]).accessibilityIdentifier("player-rating-\($0.id)")
            }
        }
    }

    private func row(_ reading: SkillReading, note: String?, rose: Bool?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(reading.label)
                Spacer(minLength: 8)
                if let rose {
                    Image(systemName: rose ? "arrow.up" : "arrow.down").font(.footnote.weight(.bold))
                        .foregroundStyle(rose ? Color.accentColor : FileTone.down)
                }
                Text(verbatim: reading.text).fontWeight(.semibold).monospacedDigit()
            }
            RatingBar(low: reading.low, high: reading.high)
            if let note { Text(note).font(.caption).foregroundStyle(Color.secondary) }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(reading.label), \(reading.known ? String(reading.low) : "\(reading.low) to \(reading.high)")"
                                 + (rose.map { $0 ? ", up last season" : ", down last season" } ?? "") + (note.map { ". " + $0 } ?? "")))
    }
}

private struct RatingBar: View {
    let low, high: Int

    private func fraction(_ rating: Int) -> CGFloat { CGFloat(min(99, max(25, rating)) - 25) / 74 }

    var body: some View {
        GeometryReader { space in
            let start = space.size.width * fraction(low), end = space.size.width * fraction(high)
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                if low == high {
                    Capsule().fill(Color("PitchAccent")).frame(width: max(6, end))
                } else {
                    Capsule().fill(Color("PitchAccent").opacity(0.45)).frame(width: max(6, end - start)).offset(x: start)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
