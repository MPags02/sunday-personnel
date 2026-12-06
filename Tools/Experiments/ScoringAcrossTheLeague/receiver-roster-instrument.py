from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
start = source.index("    private mutating func playWeek() throws {")
end = source.index("\n    mutating func recoverMedicalTime", start)
before, week, after = source[:start], source[start:end], source[end:]
stages = (
    ("        calendarEvents = nil", "week start"),
    ("        settleWaivers()", "waivers"),
    ("        let practice = openingPracticeRecruitment ? try fillRivalPracticeSquads() : []", "practice recruitment"),
    ("        let rivalVacancy = try prepareRivalRosters()", "reserve review"),
    ("        if week == 1 { reviewRivalVeteranExtensions() }", "contract extensions"),
    ("        if week.isMultiple(of: 2) && week <= 9 { runTradeDesk() }", "trade desk"),
    ("        if rivalVacancy || dueForUpgradeReview || market?.offers.isEmpty == false { try resolveMarketRound(settlingWaivers: false) }", "market"),
    ("        try finishPracticeInvitations(practice)", "practice invitations"),
    ("        reviewRivalQuarterbackRooms()", "before kickoff"),
    ("        updateAvailability(injuries)", "postgame availability"),
)

def insert_after(text, line, statement):
    anchor = "\n" + line + "\n"
    if text.count(anchor) != 1:
        raise ValueError(f"Expected a single hook for {line}")
    return text.replace(anchor, anchor + statement + "\n")

for anchor, stage in stages:
    week = insert_after(week, anchor, f'        ReceiverRosterAudit.record(self, "{stage}")')
week = insert_after(week, "            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)",
                    "            ReceiverRosterAudit.recordGame(fixture, home: home.team, away: away.team, final: game)")
roll = "\n        week += 1\n"
assert week.count(roll) == 1
week = week.replace(roll, '\n        ReceiverRosterAudit.record(self, "week end")' + roll)
path.write_text(before + week + after)
