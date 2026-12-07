import unittest

from audit_simulation import check_stopped_catch_credit


class StoppedCatchCreditTests(unittest.TestCase):
    def catch(self, **play):
        return {"events": [{"id": 9, "kind": "completion", "pass": {"catchPursuit": {"beatenDefenderID": 31}}, **play}]}

    def test_a_stopped_escape_names_its_tackler(self):
        check_stopped_catch_credit(self.catch(tackle={"playerID": 44}))
        # A score, a run out of bounds, a fumble and a held receiver need no pursuit tackler here.
        check_stopped_catch_credit(self.catch(points=6))
        check_stopped_catch_credit(self.catch(ranOutOfBounds=True))
        check_stopped_catch_credit(self.catch(contactFumble={"carrierID": 80}))
        check_stopped_catch_credit({"events": [{"id": 1, "kind": "completion", "pass": {}}]})
        check_stopped_catch_credit({"events": [{"id": 2, "kind": "run"}]})
        with self.assertRaisesRegex(ValueError, "names no tackler"):
            check_stopped_catch_credit(self.catch())


if __name__ == "__main__":
    unittest.main()
