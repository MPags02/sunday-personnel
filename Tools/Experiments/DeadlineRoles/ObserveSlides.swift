import Foundation
@testable import PersonnelCore

let career = Career(seed: 72_251)
var slides = [String: Int]()
for fixture in career.schedule.prefix(36) {
    var match = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                 seed: UInt64(9_256 + fixture.id))
    for play in match.finish().events where play.pass?.scrambleSlide == true {
        let saved = try PropertyListEncoder().encode(play)
        let restored = try PropertyListDecoder().decode(PlayEvent.self, from: saved)
        let call = play.pass?.screen?.rawValue ?? "ordinary dropback"
        let text = restored.film(name: career.filmNameLookup()).result
        precondition(restored.tackle == nil && restored.ranOutOfBounds != true && text.contains(" · slide"))
        if let screen = play.pass?.screen { precondition(text.hasSuffix(" · " + screen.rawValue.lowercased())) }
        if slides[call] == nil {
            print("Fixture",fixture.id,"quarter",restored.quarter,"clock",restored.seconds,"play",restored.id,
                  restored.carrierID.flatMap { id in career.clubs.flatMap(\.players).first { $0.id == id }?.name } ?? "unknown",
                  call,text)
        }
        slides[call,default: 0] += 1
    }
}
print("Actual saved slides", slides.sorted { $0.key < $1.key })
