import unittest
from collections import defaultdict

from audit_simulation import record_yardage_opportunities, yardage_by_position


class PositionYardageTests(unittest.TestCase):
    def test_assigns_the_players_own_stat_and_keeps_negative_gains(self):
        games = defaultdict(lambda: defaultdict(list))
        roles = {(2026, who): (who, pos) for who, pos in [('7','WR'), ('9','RB'), ('11','TE'), ('3','QB')]}
        box = {"rushing": {"9": -2, "7": 16}, "carries": {"9": 1, "7": 1}, "receiving": {"7": 150, "9": 30},
               "targets": {"7": 8, "9": 6, "11": 1, "3": 1, "50": 1}}
        record_yardage_opportunities(games, {"7","9","11","3","50"}, box, 2026, roles)
        self.assertEqual(dict(games), {"RB": {"9": [(1,-2)]}, "TE": {"11": [(1,0)]}, "WR": {"7": [(8,150)]}})

    def test_counts_opportunities_and_follows_the_same_player_across_complete_years(self):
        seasons = {2026: {"WR": {"1": [(8,150)] * 10 + [(1,-1), (0,0)], "2": [(3,99)]}},
                   2027: {"WR": {"1": [(6,100)] * 10, "3": [(8,150)] * 10}},
                   2029: {"WR": {"3": [(8,150)] * 10}}}
        result = yardage_by_position(seasons)
        first = result[2026]["WR"]
        self.assertEqual((first["100_yard_games"], first["150_yard_games"], first["1500_yard_players"]), (10,10,0))
        self.assertEqual(first["1000_yard_players_games_with_a_carry_or_target"], 11)
        self.assertEqual(first["under_40_yards_in_those_games"], 1)
        self.assertEqual(first["by_targets"]["8-9"], {"games": 10, "opportunities": 80, "yards": 1500, "100_yard_games": 10})
        self.assertEqual(first["by_targets"]["1-4"]["yards"], 98)
        self.assertEqual(result[2027]["WR"]["consecutive_1000_yard_players"], 1)
        self.assertEqual(result[2027]["WR"]["previous_1000_yard_players"], 1)
        self.assertNotIn("previous_1000_yard_players", result[2029]["WR"])
