import SwiftUI

// The Office's Club cards (#529): the owner's goal with the season's progress and the GM's job security,
// and the finished season as figures. The staff card lives with the staff table in StaffRooms.swift.

private func placeWord(_ n: Int) -> String {
    let tens = n % 100
    if (11...13).contains(tens) { return "\(n)th" }
    switch n % 10 {
    case 1: return "\(n)st"
    case 2: return "\(n)nd"
    case 3: return "\(n)rd"
    default: return "\(n)th"
    }
}

/// How many missed targets the GM has left, as filled and empty pips. The word beside it carries the meaning.
private struct SecurityPips: View {
    let left, of: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(1, of), id: \.self) { index in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(index < left ? Color("PitchAccent") : Color(uiColor: .tertiarySystemFill))
                    .frame(width: 14, height: 8)
            }
        }
        .accessibilityHidden(true)
    }
}

/// What the owner wants this season, how the season stands against it, and how safe the GM's job is.
struct OwnerCard: View {
    let career: Career
    let club: Int

    var body: some View {
        let office = career.offices[club]
        let report = career.ownershipReport(for: club)
        let row = Standings.table(career.schedule)[club]
        let games = row.wins + row.losses + row.ties
        let spring = career.personnelYear != career.year
        // A wins goal can be drawn as a bar. A playoff goal is told by the owner's own line under it.
        let needed = office.targetWins < 8 ? office.targetWins : 9
        let horizon = max(1, career.humanReviewHorizon(for: club))
        let left = career.isJobSecure ? horizon : max(0, horizon - (career.staffOffice?.pressure[club] ?? 0))
        let word = career.isJobSecure ? "Guaranteed" : left >= 3 ? "Secure" : left == 2 ? "Steady" : left == 1 ? "Hot seat" : "At risk"
        DeskCard {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(String(career.personnelYear)) GOAL").font(.caption2.weight(.bold))
                        .foregroundStyle(Color.secondary)
                    Text(verbatim: office.condition).font(.system(.title3, design: .serif).bold())
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("owner-goal")
                if !spring, games > 0, office.targetWins < 10 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "\(row.wins) of \(needed) wins").font(.footnote.weight(.semibold)).monospacedDigit()
                        SheetBar(value: Double(row.wins) / Double(max(1, needed)))
                    }
                    .accessibilityElement(children: .combine)
                }
                if let progress = report.progress {
                    Text(verbatim: progress).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(verbatim: "Job security").font(.subheadline).foregroundStyle(Color.secondary)
                        Spacer(minLength: 8)
                        SecurityPips(left: left, of: horizon)
                        Text(verbatim: word).font(.subheadline.weight(.semibold))
                            .foregroundStyle(left <= 1 && !career.isJobSecure ? Palette.alert : Color.primary)
                    }
                    Text(verbatim: report.pressure).font(.footnote).foregroundStyle(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Job security"))
                .accessibilityValue(Text(verbatim: "\(word). \(report.pressure)"))
                .accessibilityIdentifier("owner-job-security")
                if let review = report.priorReview {
                    Divider()
                    Text(verbatim: review).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// The finished season as figures: record, division place, points with their league ranks, and the champion.
struct SeasonReviewCard: View {
    let career: Career
    let club: Int
    let champion: Int

    var body: some View {
        let table = Standings.table(career.schedule)
        let division = Standings.ranked(table.filter { $0.id / 4 == club / 4 })
        let mine = table[club]
        let scoring = table.filter { $0.pointsFor > mine.pointsFor }.count + 1
        let defense = table.filter { $0.pointsAgainst < mine.pointsAgainst }.count + 1
        let place = division.firstIndex(where: { $0.id == club })
        DeskCard {
            VStack(alignment: .leading, spacing: 10) {
                SheetTiles(tiles: [
                    SheetTile(label: "Your record", value: mine.label),
                    SheetTile(label: "Division finish", value: place.map { "\(placeWord($0 + 1)) of \(division.count)" } ?? "Unranked"),
                    SheetTile(label: "Points for", value: "\(mine.pointsFor.formatted()) · \(placeWord(scoring))"),
                    SheetTile(label: "Points against", value: "\(mine.pointsAgainst.formatted()) · \(placeWord(defense))"),
                ])
                Divider()
                HStack {
                    Text(verbatim: "Champion").font(.subheadline).foregroundStyle(Color.secondary)
                    Spacer(minLength: 8)
                    Text(verbatim: career.clubs[champion].name).font(.system(.subheadline, design: .serif).weight(.semibold))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
