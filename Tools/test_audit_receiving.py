import plistlib
import unittest

from audit_simulation import audit, receiving_leaders


class ReceivingLeaderTests(unittest.TestCase):
    def test_tied_leaders_and_other_record_seasons_keep_actual_opportunities(self):
        def line(yards):
            return {"receivingYards": yards, "targets": 160, "catches": 120}

        lines = {str(i): line(yards) for i, yards in enumerate([2100, 2100, 2000, 1999])}
        lines["1"]["film"] = {"receivingDepth": {"targets": 100, "deepTargets": 24, "deepCatches": 9}}
        report = receiving_leaders(lines)
        self.assertEqual(set(report), {"0", "1", "2"})
        self.assertTrue(report["0"]["season_leader"])
        self.assertTrue(report["1"]["season_leader"])
        self.assertFalse(report["2"]["season_leader"])
        self.assertEqual(report["0"]["yards_per_target"], 13.12)
        self.assertEqual(report["0"]["yards_per_catch"], 17.5)
        self.assertEqual(report["0"]["catch_pct"], 75)
        self.assertNotIn("charted_targets", report["0"])
        self.assertEqual(report["1"]["charted_targets"], 100)
        self.assertEqual(receiving_leaders({"0": {"receivingYards": 0}}), {})

    def test_a_traded_receiver_has_a_separate_denominator_for_each_club(self):
        games = []
        for index in range(272):
            home_players = [1, 3] if index == 0 else [1]
            away_players = [2, 3] if index == 1 else [2]
            counts = {"passAttempts": {"1": 20, "2": 30}}
            if index in (0, 1):
                counts.update({"targets": {"3": index + 2}, "receiving": {"3": 80 + index * 20}})
            games.append({"year": 2030, "fixture": index, "week": 1 + index % 18, "home": 0, "away": 1,
                          "homePlayers": home_players, "awayPlayers": away_players, "homePoints": 0, "awayPoints": 0,
                          "counts": plistlib.dumps(counts)})
        career = {"history": [{"year": 2030}], "year": 2031, "schedule": [], "leagueGameStats": games,
                  "playerHistory": {"3": [{"year": 2030, "name": "Test Receiver", "position": "WR",
                                           "line": {"receivingYards": 180, "targets": 5, "catches": 2}}]}}
        def leader():
            return audit(career)["receiving_leaders_and_2000_yard_seasons"][2030]["3"]

        row = leader()
        self.assertEqual(row["by_club"][0]["full_season_team_attempts"], 20 * 272)
        self.assertEqual(row["by_club"][1]["full_season_team_attempts"], 30 * 272)
        self.assertEqual([row["by_club"][club]["targets"] for club in (0, 1)], [2, 3])
        self.assertEqual((row["highest_game_yards"], row["games_with_100_yards"]), (100, 1))
        games.pop()
        self.assertNotIn("by_club", leader())
