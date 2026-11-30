import unittest

from audit_simulation import running_back_age_report


class RunningBackAgeTests(unittest.TestCase):
    def test_spring_aging_retirement_and_missing_identity_preserve_season_workloads(self):
        age_at_end = {"id": 5, "age": 32}
        young_back = {"id": 8, "age": 22}
        retired = {"athlete": {"id": 9, "age": 34}, "year": 2030}
        history = {str(i): [{"year": 2030, "position": "RB", "name": f"Back {i}"}] for i in (5, 8, 9, 10)}
        career = {"year": 2030, "clubs": [{"players": [age_at_end]}], "retirees": [retired],
                  "market": {"phase": "Season review", "reserves": {"practice": {"4": [young_back]}}},
                  "playerHistory": history}
        season = {"5": {"rushes": 100, "rushYards": 480}, "8": {"rushes": 1, "rushYards": 4},
                  "9": {"rushes": 240, "rushYards": 1080}, "10": {"rushes": 9, "rushYards": 30}}
        def report():
            return running_back_age_report(career, {2030: season}, {2030})
        before = report()
        chart = before["seasons"][2030]
        self.assertEqual(chart["rb_carries"], 350)
        self.assertEqual(chart["age_bands"]["Age unavailable"]["carries"], 9)
        self.assertEqual(chart["age_bands"]["30–32"]["yards_per_carry"], 4.8)
        self.assertEqual(chart["age_bands"]["33 and older"]["share_of_rb_carries_pct"], 68.57)
        self.assertEqual(chart["age_bands"]["25 and younger"]["carries"], 1)
        self.assertEqual(before["1000_yard_seasons_at_33_or_older"], [
            {"year": 2030, "player_id": "9", "name": "Back 9", "age": 33, "carries": 240, "rushing_yards": 1080}])
        career["market"]["phase"] = "Retention"
        age_at_end["age"] += 1
        young_back["age"] += 1
        self.assertEqual(report(), before)
