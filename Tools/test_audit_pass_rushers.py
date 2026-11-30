import unittest
from collections import Counter, defaultdict

from audit_simulation import leading_pass_rushers, pass_rusher_careers, record_rusher_games, season_sack_leaders


class PassRusherAuditTests(unittest.TestCase):
    def test_team_share_follows_actual_game_participation_across_a_trade(self):
        leaders = {"7"}
        games = defaultdict(Counter)
        record_rusher_games(games, leaders, {"7", "8"}, {"7": 2, "8": 3})
        record_rusher_games(games, leaders, {"8", "9"}, {"8": 6})
        record_rusher_games(games, leaders, {"7", "10"}, {"7": 0.5, "10": 0.5})
        record_rusher_games(games, leaders, {"7", "10"}, {})
        seasons = {2026: {"7": {"defensiveSacks": 2.5, "pressures": 8, "film": {
            "rushOpportunities": 35, "rushPressureSample": {"rushes": 35, "joined": 2}}}},
                   2027: {"7": {"defensiveSacks": 1, "pressures": 2, "film": {"rushOpportunities": 12}}},
                   2028: {"7": {"defensiveSacks": 12}}}
        observed = pass_rusher_careers(["7"], seasons, {2026, 2027}, {2026: games}, {(2026, "7"): ("Rush", "EDGE")})[0]
        self.assertEqual(observed["credited_sacks"], 3.5)
        self.assertEqual(observed["share_of_club_sacks_in_games_played"], 0.4167)
        self.assertEqual(observed["game_books_in_fully_archived_seasons"], {
            "games_with_snaps": 3, "credited_sacks": 2.5, "club_sacks_in_games_played": 6,
            "games_without_a_sack": 1, "games_with_two_or_more_sacks": 1, "most_sacks_in_one_game": 2})
        new, old = observed["seasons"]
        self.assertEqual(new["sacks_per_100_recorded_pressures"], 31.2)
        self.assertEqual(new["additional_pressures"], 2)
        self.assertIsNone(old["game_books"])
        self.assertIsNone(old["sacks_per_100_recorded_pressures"])
        self.assertEqual(observed["name"], "Rush")

    def test_season_records_include_tied_half_sacks_and_one_year_peaks(self):
        regulars = {str(i): {"defensiveSacks": 12} for i in range(5)}
        seasons = {2031: regulars, 2032: {**regulars, "8": {"defensiveSacks": 18.5, "pressures": 51},
                                        "9": {"defensiveSacks": 18.5, "film": {"rushOpportunities": 294}}}}
        self.assertNotIn("8", leading_pass_rushers(seasons, set(seasons)))
        result = season_sack_leaders(2032, seasons[2032], {(2032, "8"): ("Holt", "EDGE")})
        self.assertEqual(set(result), {"8", "9"})
        self.assertEqual((result["8"]["name"], result["8"]["sacks"], result["8"]["pressures"]), ("Holt", 18.5, 51))
        self.assertIsNone(result["8"]["named_rushes"])
        self.assertEqual(result["9"]["named_rushes"], 294)
        self.assertEqual(season_sack_leaders(2033, {"7": {"defensiveSacks": 0}}, {}), {})

    def test_fifth_place_ties_and_unfinished_year(self):
        seasons = {2026: {str(i): {"defensiveSacks": value} for i, value in enumerate((9, 8, 7, 6, 5, 5, 3))},
                   2027: {"6": {"defensiveSacks": 10}}}
        self.assertEqual(leading_pass_rushers(seasons, {2026}), ["0", "1", "2", "3", "4", "5"])
