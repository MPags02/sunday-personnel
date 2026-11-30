import unittest

from compare_nfl_designed_run_fumbles import classify


def carry(**changes):
    fields = dict(season_type="REG", play_type="run", rush_attempt="1", rusher_player_id="RB",
                  posteam="BUF", defteam="NYJ", fumble="1", fumbled_1_player_id="RB", fumbled_1_team="BUF",
                  forced_fumble_player_1_player_id="LB", fumble_recovery_1_team="NYJ", fumble_recovery_1_player_id="S",
                  aborted_play="0")
    fields.update(changes)
    return fields


class DesignedRunRecoveryTests(unittest.TestCase):
    def test_distinguishes_a_runner_stripped_after_the_exchange_from_a_dropped_snap(self):
        roster = {"RB": "RB", "S": "DB", "Q": "QB"}
        role, snap, fumbles = classify(carry(), roster)
        self.assertEqual((role, snap, fumbles["named_forcing_defender"], fumbles["first_recoverer/opponent/DB"]), ("RB", "ordinary", 1, 1))
        failed = carry(rusher_player_id="Q", fumbled_1_player_id="Q", fumble_recovery_1_team="BUF",
                       fumble_recovery_1_player_id="Q", aborted_play="1", forced_fumble_player_1_player_id="")
        role, snap, fumbles = classify(failed, roster)
        self.assertEqual((role, snap, fumbles["named_forcing_defender"], fumbles["carrier_recovered"]), ("QB", "aborted", 0, 1))

    def test_loose_ball_out_of_bounds_does_not_invent_a_recoverer(self):
        play = carry(fumble_out_of_bounds="1", fumble_recovery_1_team="", fumble_recovery_1_player_id="")
        _, _, fumbles = classify(play, {})
        self.assertEqual((fumbles["out_of_bounds"], fumbles["recovering_team/unknown"]), (1, 1))
        self.assertFalse(any(k.startswith("first_recoverer/") for k in fumbles))
        self.assertEqual(classify(carry(fumbled_1_player_id="other"), {})[2], {"carries": 1})
        self.assertIsNone(classify(carry(penalty="1"), {}))
