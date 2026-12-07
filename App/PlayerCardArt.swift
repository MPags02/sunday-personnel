import SwiftUI
import UIKit

private func cardColor(_ hex: String) -> UIColor {
    let n = UInt32(hex, radix: 16) ?? 0
    return UIColor(red: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255,
                   blue: CGFloat(n & 255) / 255, alpha: 1)
}

private enum PortraitArt {
    struct Source: Decodable { let ink, path: String; let width: Double? }
    struct Shape { let ink: String; let path: CGPath; let width: CGFloat }
    static let parts: [String:[Shape]] = {
        guard let data = NSDataAsset(name: "PlayerArt")?.data,
              let art = try? JSONDecoder().decode([String:[Source]].self, from: data) else { return [:] }
        return art.mapValues { group in group.map { Shape(ink: $0.ink, path: path($0.path), width: CGFloat($0.width ?? 0)) } }
    }()

    // The shared drawing file uses absolute M, L, Q, C and Z operations with space-delimited coordinates.
    static func path(_ source: String) -> CGPath {
        let result = CGMutablePath()
        var tokens = source.split(separator: " ").makeIterator()
        func point() -> CGPoint {
            guard let x = tokens.next().flatMap({ Double($0) }), let y = tokens.next().flatMap({ Double($0) }) else {
                preconditionFailure("Invalid player art coordinate")
            }
            return CGPoint(x: x,y: y)
        }
        while let op = tokens.next() {
            switch op {
            case "M": result.move(to: point())
            case "L": result.addLine(to: point())
            case "Q": let control = point(); result.addQuadCurve(to: point(), control: control)
            case "C": let a = point(), b = point(); result.addCurve(to: point(), control1: a, control2: b)
            case "Z": result.closeSubpath()
            default: preconditionFailure("Invalid player art command")
            }
        }
        return result
    }
}

struct ClubCrest: View {
    let club: Int
    private static let marks: [CGImage?] = {
        guard let atlas = UIImage(named: "ClubCrests")?.cgImage else { return [] }
        let side = atlas.width / 8
        return ClubIdentity.all.map { team in
            atlas.cropping(to: CGRect(x: team.id % 8 * side, y: team.id / 8 * side, width: side, height: side))
        }
    }()
    var body: some View {
        if Self.marks.indices.contains(club), let mark = Self.marks[club] {
            Image(decorative: mark, scale: 1).resizable().interpolation(.high).scaledToFit().accessibilityHidden(true)
        }
    }
}

struct ClubKits: View {
    let club: ClubIdentity
    var body: some View {
        HStack(spacing: 18) {
            ClubCrest(club: club.id).frame(width: 62,height: 62)
            sample(club.home, "Home")
            sample(club.away, "Away")
        }.accessibilityElement(children: .ignore).accessibilityLabel("Home and away uniforms, \(club.colorNames)")
            .accessibilityIdentifier("club-uniforms")
    }
    private func sample(_ kit: ClubUniform, _ label: String) -> some View {
        VStack(spacing: 0) {
            ClubUniformIcon(kit: kit).frame(width: 52,height: 58)
            Text(label).font(.caption)
        }
    }
}

struct ClubUniformIcon: View {
    let kit: ClubUniform
    var body: some View {
        Canvas { canvas, size in
            canvas.withCGContext { c in
                let colors = kit.colors
                c.scaleBy(x: size.width / 180, y: size.height / 200)
                for shape in PortraitArt.parts["uniform"] ?? [] {
                    guard let ink = colors[shape.ink] else { continue }
                    c.setFillColor(cardColor(ink).cgColor)
                    c.addPath(shape.path)
                    c.fillPath()
                }
            }
        }.accessibilityHidden(true)
    }
}

struct ClubScoreLine: View {
    let club: GameClub
    let points: Int
    let away: Bool
    var body: some View {
        HStack {
            ClubUniformIcon(kit: away ? ClubIdentity.all[club.id].away : ClubIdentity.all[club.id].home).frame(width: 27,height: 30)
            LabeledContent(club.name, value: String(points))
        }.accessibilityElement(children: .combine)
    }
}

struct PlayerPortraitView: View {
    let portrait: PlayerPortrait
    var body: some View {
        Canvas { canvas, size in
            let palette = portrait.colors.mapValues { cardColor($0).cgColor }
            canvas.withCGContext { c in
                c.scaleBy(x: size.width / 180, y: size.height / 200)
                c.setLineCap(.round); c.setLineJoin(.round)
                for layer in portrait.layers {
                    c.saveGState()
                    c.concatenate(CGAffineTransform(a: layer.sx,b: 0,c: 0,d: layer.sy,tx: layer.dx,ty: layer.dy))
                    if let name = layer.clip, let outline = PortraitArt.parts[name]?.first {
                        c.addPath(outline.path); c.clip()
                    }
                    for shape in PortraitArt.parts[layer.part] ?? [] {
                        guard let ink = palette[shape.ink] else { continue }
                        c.addPath(shape.path)
                        if shape.width == 0 { c.setFillColor(ink); c.fillPath() }
                        else { c.setStrokeColor(ink); c.setLineWidth(shape.width); c.strokePath() }
                    }
                    c.restoreGState()
                }
            }
        }
        .aspectRatio(0.9, contentMode: .fit).clipped().accessibilityHidden(true)
    }
}

struct PlayerHeadshot: View {
    let athlete: Athlete
    let career: Career
    let affiliation: String
    /// Enlarges the portrait, such as on a report's opening card.
    var scale: CGFloat = 1
    var body: some View {
        let portrait = PlayerPortrait(career: career.id, player: athlete.id, affiliation: affiliation)
        PlayerPortraitView(portrait: portrait).frame(width: 37 * scale, height: 41 * scale)
            .background(Color(uiColor: cardColor(portrait.ground))).clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// The one small player face for list and table rows that only know a player's id: stat leaders (#477),
/// honors, records and history rows (#487) and every other redesigned table.
struct PlayerFace: View {
    let career: UUID
    let playerID: Int
    let affiliation: String
    /// A fixed width, or nil to follow Dynamic Type from 30 points.
    var fixedWidth: CGFloat?
    @ScaledMetric(relativeTo: .body) private var scaledWidth: CGFloat = 30

    init(career: UUID, playerID: Int, affiliation: String, width: CGFloat? = nil) {
        self.career = career
        self.playerID = playerID
        self.affiliation = affiliation
        self.fixedWidth = width
    }

    /// A face from the record alone: the club he is shown with, or nil for a player without one.
    init(career: Career, player: Int, club: Int?, width: CGFloat? = nil) {
        let affiliation = club.flatMap { career.clubs.indices.contains($0) ? career.clubs[$0].name : nil } ?? ""
        self.init(career: career.id, playerID: player, affiliation: affiliation, width: width)
    }

    var body: some View {
        let width = fixedWidth ?? scaledWidth
        let portrait = PlayerPortrait(career: career, player: playerID, affiliation: affiliation)
        PlayerPortraitView(portrait: portrait).frame(width: width, height: width * 10 / 9)
            .background(Color(uiColor: cardColor(portrait.ground))).clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// A coach's face (#483). Coaches have no saved appearance, so the face is drawn from the coach's permanent id on
/// its own portrait seed (a negative number no player id uses), and stays the same for the whole career.
struct CoachHeadshot: View {
    let coachID: Int
    let career: Career
    let affiliation: String
    var height: CGFloat = 38

    init(coach: StaffMember, career: Career, affiliation: String, height: CGFloat = 38) {
        self.init(coachID: coach.id, career: career, affiliation: affiliation, height: height)
    }

    /// A coach known only by his id, such as a filed appointment on the League wire (#497).
    init(coachID: Int, career: Career, affiliation: String, height: CGFloat = 38) {
        self.coachID = coachID
        self.career = career
        self.affiliation = affiliation
        self.height = height
    }

    var body: some View {
        let portrait = PlayerPortrait(career: career.id, player: -1 - coachID, affiliation: affiliation)
        PlayerPortraitView(portrait: portrait).frame(width: height * 0.9, height: height)
            .background(Color(uiColor: cardColor(portrait.ground)))
            .clipShape(RoundedRectangle(cornerRadius: height / 9, style: .continuous))
    }
}

struct FootballPlayerCard: View {
    let face: PlayerCardFace
    /// A second figure between the grade and the context, such as the club's potential read on a player file.
    var middle: (label: String, value: String)? = nil
    var body: some View {
        let names = face.name.split(separator: " ")
        let accent = Color(uiColor: cardColor(face.portrait.accent))
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if let club = face.portrait.clubID { ClubCrest(club: club).frame(width: 23,height: 23) }
                        Text(face.edition.uppercased()).font(.caption2.bold()).foregroundStyle(accent)
                    }
                    Text(names.dropLast().joined(separator: " ")).font(.system(.title3,design:.serif).italic())
                    Text((names.last.map(String.init) ?? face.name).uppercased())
                        .font(.system(.title,design:.default,weight:.black).width(.condensed)).minimumScaleFactor(0.5).lineLimit(1)
                    Text("\(face.position)  /  \(face.affiliation)  /  Age \(face.age)").font(.caption.bold())
                }.padding(.leading,12).padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading)
                PlayerPortraitView(portrait:face.portrait).frame(width:106,height:118).background(.white.opacity(0.08))
            }.background(LinearGradient(colors:[Color(uiColor:cardColor(face.portrait.ground)),Color(uiColor:cardColor(face.portrait.field))],startPoint:.leading,endPoint:.trailing))
            HStack {
                VStack(alignment:.leading) { Text(face.gradeLabel.uppercased()).font(.caption2); Text(face.grade).bold().foregroundStyle(accent) }
                if let middle {
                    VStack(alignment:.leading) { Text(middle.label.uppercased()).font(.caption2); Text(middle.value).bold().foregroundStyle(accent) }
                        .padding(.leading,14)
                }
                Spacer()
                VStack(alignment:.trailing) { Text(face.contextLabel.uppercased()).font(.caption2); Text(face.context).bold() }
            }.padding(.horizontal,12).padding(.vertical,5).background(Color(red:0.09,green:0.14,blue:0.15))
        }.foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius:5))
            .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(accent.opacity(0.7)))
            .accessibilityElement(children:.combine)
    }
}
