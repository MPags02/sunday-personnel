import plistlib
import unittest

from audit_simulation import audit, receiving_leaders


class ReceivingLeaderTests(unittest.TestCase):
    def test_tied_leaders_and_other_record_seasons_keep_actual_opportunities(self):
        def line(yards):
            return {"receivingYards": yards, "targets": 160, "catches": 120}

        lines = {str(i): line(yards) for i, yards in enumerate([2100, 2100, 2000, 1999])}
        lines["3"]["catches"] = 119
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

    def test_tied_reception_leaders_are_followed_even_without_the_yardage_title(self):
        report = receiving_leaders({"11": {"catches": 91, "receivingYards": 1505},
                                    "14": {"catches": 153, "receivingYards": 1234},
                                    "88": {"catches": 153, "receivingYards": 1408}})
        self.assertFalse(report["11"]["receptions_leader"])
        for player in ("14", "88"):
            self.assertTrue(report[player]["receptions_leader"])
            self.assertFalse(report[player]["season_leader"])

    def test_underneath_windows_and_checkdowns_have_distinct_denominators(self):
        line = {"receivingYards": 1555, "targets": 179, "catches": 163, "film": {
            "firstReads": 175, "wonWindow": 152, "catchableTargets": 164, "drops": 1,
            "assignments": {"secondRoutes": {"reads": 14, "openings": 12, "targets": 13, "catches": 12}},
            "outletTargets": {"chartedTargets": 179, "outlets": 0, "catches": 0}}}
        leader = receiving_leaders({"11": line})["11"]
        self.assertEqual((leader["first_read_windows_won"], leader["first_read_opportunities"]), (152, 175))
        self.assertEqual((leader["second_read_windows_won"], leader["second_read_opportunities"]), (12, 14))
        self.assertEqual((leader["second_read_targets"], leader["second_read_catches"]), (13, 12))
        self.assertEqual((leader["outlet_targets"], leader["targets_charted_for_outlets"]), (0, 179))
        self.assertEqual((leader["catchable_targets"], leader["drops"]), (164, 1))
        del line["film"]
        for field in ("first_read_opportunities", "second_read_opportunities", "outlet_targets", "catchable_targets"):
            self.assertNotIn(field, receiving_leaders({"11": line})["11"])

    def test_a_traded_receiver_has_a_separate_denominator_for_each_club(self):
        games = []
        for index in range(272):
            home_players = [1, 3] if index == 0 else [1]
            away_players = [2, 3] if index == 1 else [2]
            counts = {"passAttempts": {"1": 20, "2": 30}}
            if index in (0, 1):
                counts.update({"targets": {"3": index + 2}, "catches": {"3": 1}, "receiving": {"3": 80 + index * 20}})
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
        self.assertEqual([(game["club"], game["opponent"], game["catches"], game["club_attempts"])
                          for game in row["game_log"]], [(0, 1, 1, 20), (1, 0, 1, 30)])
        self.assertEqual(row["games_with_10_catches"], 0)
        games.pop()
        self.assertNotIn("by_club", leader())
        self.assertNotIn("game_log", leader())
