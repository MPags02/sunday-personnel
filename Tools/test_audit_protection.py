import plistlib
import unittest

from audit_simulation import audit, scramble_profiles, team_sack_history


class ProtectionAccountingTests(unittest.TestCase):
    def partial_season(self, weekly, season):
        game = {"year": 2026, "week": 1, "fixture": 3, "home": 1, "away": 0, "homePlayers": [9], "awayPlayers": [],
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

    def test_scramble_groups_weight_dropbacks_and_keep_zero_scrambles(self):
        rows = [(300, 15, 0, 0), (350, 21, 14, 70), (550, 27, 22, 140), (400, 32, 40, 320)]
        result = scramble_profiles(rows)
        self.assertIsNone(result["least often"]["yards_per_scramble"])
        self.assertEqual(result["middle half"]["sack_pct"], 5.33)
        self.assertEqual(result["most often"]["scramble_pct"], 10)

    def test_team_sack_changes_require_the_same_club_in_consecutive_seasons(self):
        report = team_sack_history({(2027, 5): 96, (2028, 5): 13, (2030, 5): 58, (2028, 8): 28})
        self.assertEqual(report["consecutive_team_seasons"], 1)
        self.assertEqual(report["largest_year_to_year_changes"][0]["change"], -83)


if __name__ == "__main__":
    unittest.main()
