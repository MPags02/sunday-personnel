import plistlib
import unittest

from audit_simulation import audit


class ProtectionAccountingTests(unittest.TestCase):
    def partial_season(self, weekly, season):
        game = {"year": 2026, "week": 1, "fixture": 3, "homePlayers": [9], "awayPlayers": [],
                "homePoints": 0, "awayPoints": 0, "counts": plistlib.dumps(weekly)}
        return {"year": 2026, "history": [], "schedule": [{"id": 3, "week": 1, "homeScore": 0, "awayScore": 0}],
                "leagueGameStats": [game], "statistics": {"9": {"film": season}}}

    def test_weekly_protection_matches_charted_season_totals_including_zero(self):
        weekly = {"chartedPassBlocks": {"9": 18}}
        season = {"sackProtection": {"sets": 18, "sacksAllowed": 0}}
        self.assertFalse(audit(self.partial_season(weekly, season))["accounting_errors"])
        season["sackProtection"]["sacksAllowed"] = 1
        errors = audit(self.partial_season(weekly, season))["accounting_errors"]
        self.assertEqual(errors, {"weekly / season sacksAllowed": 1})

    def test_older_uncharted_blocks_and_a_sack_without_a_matching_assignment(self):
        self.assertFalse(audit(self.partial_season({}, {"passBlocks": 18}))["accounting_errors"])
        errors = audit(self.partial_season({"sacksAllowed": {"9": 1}}, {}))["accounting_errors"]
        self.assertIn("game sacks allowed within charted blocks", errors)


if __name__ == "__main__":
    unittest.main()
