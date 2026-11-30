import unittest
from compare_nfl_forced_fumble_tackles import tackle_role


class ForcedFumbleTackleReferenceTests(unittest.TestCase):
    def setUp(self):
        self.play = {"season_type": "REG", "play_type": "run", "rush_attempt": "1", "fumble": "1",
                     "posteam": "A", "defteam": "B", "rusher_player_id": "runner",
                     "fumbled_1_team": "A", "fumbled_1_player_id": "runner",
                     "forced_fumble_player_1_player_id": "stripper", "forced_fumble_player_1_team": "B"}

    def test_helper_is_distinguished_from_the_first_tackler_and_the_recovery(self):
        self.play.update({"tackle_with_assist_1_player_id": "other", "tackle_with_assist_1_team": "B",
                          "assist_tackle_2_player_id": "stripper", "assist_tackle_2_team": "B",
                          "fumble_recovery_1_player_id": "third"})
        self.assertEqual(tackle_role(self.play), ("designed_run", "assist"))
        self.play["assist_tackle_2_team"] = "A"
        self.assertEqual(tackle_role(self.play), ("designed_run", "unlisted"))

    def test_multiple_roles_and_ambiguous_changes_of_possession(self):
        for key in ("solo_tackle_1", "assist_tackle_1"):
            self.play[key + "_player_id"] = "stripper"
            self.play[key + "_team"] = "B"
        self.assertEqual(tackle_role(self.play), ("designed_run", "multiple_roles"))
        for extra in ({"aborted_play": "1"}, {"fumbled_2_player_id": "another"},
                      {"forced_fumble_player_2_player_id": "another"}, {"forced_fumble_player_1_team": "A"}):
            self.assertIsNone(tackle_role({**self.play, **extra}))
