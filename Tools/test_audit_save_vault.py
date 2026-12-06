import plistlib
import tempfile
import unittest
from pathlib import Path

from audit_simulation import read_career


class SaveVaultTests(unittest.TestCase):
    def test_version_three_save_puts_completed_seasons_back_in_front(self):
        live = {"year": 2027, "filmArchive": [{"year": 2027}], "otherPlayoffBooks": [],
                "leagueGameSeasons": {"2027": "live"}, "draftArchive": {"9": "live"},
                "injuriesByPlayer": {"1": [{"year": 2027}]}, "retirees": [{"id": 3}],
                "market": {"transactionSeasons": {"2027": ["live"]}}}
        vault = {"cutoff": 2027, "film": [{"year": 2026}], "playoffBooks": [{"year": 2026}],
                 "leagueGames": {"2026": "old"}, "transactions": {"2026": ["old"]},
                 "injuries": {"1": [{"year": 2026}], "2": [{"year": 2025}]}, "retirees": [{"id": 2}],
                 "draftClasses": {"8": "old"}}
        envelope = {"version": 3, "dynasty": {"live": plistlib.dumps(live), "pages": [plistlib.dumps({"5": []})],
                                              "players": 1, "vault": plistlib.dumps(vault)}}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "save.career"
            path.write_bytes(plistlib.dumps(envelope))
            career = read_career(path)
            self.assertEqual(read_career(path, include_history=False)["filmArchive"], career["filmArchive"])
        self.assertEqual([e["year"] for e in career["filmArchive"]], [2026, 2027])
        self.assertEqual(career["otherPlayoffBooks"], [{"year": 2026}])
        self.assertEqual(career["leagueGameSeasons"], {"2026": "old", "2027": "live"})
        self.assertEqual(career["market"]["transactionSeasons"], {"2026": ["old"], "2027": ["live"]})
        self.assertEqual(career["injuriesByPlayer"], {"1": [{"year": 2026}, {"year": 2027}], "2": [{"year": 2025}]})
        self.assertEqual([r["id"] for r in career["retirees"]], [2, 3])
        self.assertEqual(career["draftArchive"], {"8": "old", "9": "live"})
        self.assertEqual(career["playerHistory"], {"5": []})


if __name__ == "__main__":
    unittest.main()
