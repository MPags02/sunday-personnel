// Replays the unmodified 2d90f38 rival scorer against the order and results from a normal archived draft.
// Arguments: predraft CareerDisk directory, finished-draft CareerDisk directory, career UUID, optional pick numbers.
// Build with swiftc -O -I <PersonnelCore module> -L <PersonnelCore library> -lPersonnelCore against the named baseline.
// This is a diagnostic of the historical scorer. It intentionally keeps the observed selections after every pick.
import Foundation
@testable import PersonnelCore

let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let calendar = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let id = UUID(uuidString: CommandLine.arguments[3])!
var g = try CareerDisk(directory: source).load(id)
let finished = try CareerDisk(directory: calendar).load(id)
let actual = finished.draft!, gm = g.userClub!
let focus = Set(CommandLine.arguments.dropFirst(4).compactMap(Int.init))
g.userClub = actual.order[0].owner
try g.beginDraft()
g.userClub = gm
var matched = 0
for pick in actual.selected {
    let board = g.draft!, slot = board.cursor + 1
    let owner = board.order[board.cursor].owner, club = g.clubs[owner]
    let scout = g.staffMember(.scouting, club: owner), quality = scout?.evaluation ?? 65
    let depth = Dictionary(grouping: club.includingInjuredReserve(g.market?.reserves).players, by: \.position)
    let free = g.affordableDraftAlternatives(for: club, quality: quality)
    let nextPick = board.order.indices.dropFirst(slot).first { board.order[$0].owner == owner }.map { $0 + 1 } ?? 225
    let available = board.board.filter { $0.teamID == nil }
    var later: [Position: [(id: Int, grade: Int)]] = [:]
    for p in available where (p.publicRank ?? 0) >= nextPick {
        later[p.athlete.position, default: []].append((p.id, Evaluation.grade(p.athlete, observer: owner, scoutQuality: quality)))
    }
    for pos in Position.allCases {
        later[pos]?.sort { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
    }
    var floor: [Position: Int] = [:]
    for pos in Position.allCases {
        let grades = (depth[pos] ?? []).map { a -> Int in
            let years = (g.market?.contracts[a.id]?.years ?? 0) + (g.market?.extensions[a.id]?.years ?? 0)
            let reading = Evaluation.grade(a, observer: owner, scoutQuality: quality)
            return DraftCapital.incumbent(grade: reading, age: a.age, control: years, at: pos)
        }.sorted(by: >)
        let seats = pos.startingJobs(in: club.plan)
        floor[pos] = grades.count < seats ? 43 : grades[seats - 1]
    }
    var scored: [(score: Double, name: String, grade: Int, pos: Position, id: Int, role: Double, scarcity: Double)] = []
    if owner != gm {
        for p in available {
            let pos = p.athlete.position
            let grade = p.rivalDraftGrade(for: PlayerRole.preferred(at: pos, in: club.plan), club: owner, scout: scout)
            let other = later[pos]?.first { $0.id != p.id }?.grade
            let role = DraftCapital.competition(grade: grade, at: pos, seats: pos.startingJobs(in: club.plan),
                                               incumbent: floor[pos]!, veteran: free[pos], later: other)
            let scarcity = DraftCapital.scarcity(grade: grade, alternative: other)
            scored.append((DraftCapital.talent(grade, at: pos) + role + scarcity + g.random.unit() * 4,
                           p.athlete.name,grade,pos,p.id,role,scarcity))
        }
        scored.sort { $0.score > $1.score }
        if scored.first?.id == pick.id { matched += 1 }
    }
    if focus.contains(slot) {
        print("PICK", slot, club.name, "picked", pick.athlete.name, "consensus", pick.publicRank ?? 0, "QB incumbent", floor[.qb] ?? 0)
        for a in depth[.qb] ?? [] {
            let college = board.selected.first { $0.id == a.id }
            let prior = college.map { $0.rivalDraftGrade(for: PlayerRole.preferred(at: .qb, in: club.plan), club: owner, scout: scout) }
            print("ROOM", a.name, a.age, "years", g.market?.contracts[a.id]?.years ?? 0, "pro grade", Evaluation.grade(a, observer: owner, scoutQuality: quality), "picked as", prior ?? -1)
        }
        for x in scored.prefix(8) {
            print("RANK",String(format:"%.2f",x.score),x.name,x.pos.rawValue,x.grade,
                  "role",String(format:"%.2f",x.role),"scarcity",String(format:"%.2f",x.scarcity))
        }
    }
    let index = board.board.firstIndex { $0.id == pick.id }!
    g.draft?.board[index].teamID = owner
    g.draft?.board[index].draftSlot = slot
    g.draft?.selected.append(pick)
    g.draft?.cursor += 1
    g.clubs[owner].players.append(pick.athlete)
    g.market?.contracts[pick.id] = finished.market?.contracts[pick.id]
}
print("MATCHED",matched, "of",actual.selected.filter { $0.teamID != gm }.count)
