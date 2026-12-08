import lzma
import plistlib
from pathlib import Path

fixtures = Path("UITests/Fixtures")
with lzma.open(fixtures / "retention-731.career.lzma") as source:
    saved = plistlib.loads(source.read())
career = saved["career"]
club = career["userClub"]
ledger = career["market"]
assert saved["version"] == 1 and ledger["phase"] == "Retention"
player = next(player for player in career["clubs"][club]["players"] if player["id"] == 1607)
assert player["name"] == "Eric Barker" and player["position"] == "RB"
player_key = str(player["id"])
drafted = career["year"] - 2
archives = career["draftArchive"]
file = next(dict(prospect) for prospect in archives.values() if prospect.get("draftSlot") == 18)
file.update(athlete=player, teamID=club, collegeClassYear=drafted)
archives[player_key] = file
contract = ledger["contracts"][player_key]
assert len(contract["salaries"]) == 1 and contract.get("developmentalPay") is None
assert player_key not in ledger.get("extensions", {})
assert player_key not in ledger.get("fifthYearDecisions", {})
contract["fifthYearDraftClass"] = drafted
career["rookieOptionSnaps"] = {player_key: {str(year): {"snaps": 75, "clubPlays": 100}
                                        for year in range(drafted, drafted + 3)}}
career["id"] = "5D0E0008-0000-4000-8000-000000000731"
with lzma.open(fixtures / "fifth-year-option-731.career.lzma", "wb", preset=1) as output:
    plistlib.dump(saved, output, fmt=plistlib.FMT_BINARY)
