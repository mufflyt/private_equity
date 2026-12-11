"""Adversarial tests for nppes_matcher.match_provider_to_npi. Synthetic records only; no network.

Run: python3 -m unittest discover -s tests/python
"""
import math
import os
import sys
import unittest
from unittest import mock

# The matching logic uses neither pandas nor requests; stub them where they are not installed
# so the rules can be tested without the network stack. The query itself is mocked below.
for _mod in ("pandas", "requests"):
    try:
        __import__(_mod)
    except ImportError:
        sys.modules[_mod] = mock.MagicMock()

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..")))
import nppes_matcher as nm  # noqa: E402

OBGYN = [{"code": "207V00000X", "desc": "Obstetrics & Gynecology"}]
FAMILY = [{"code": "207Q00000X", "desc": "Family Medicine"}]
NP = [{"code": "363LW0102X", "desc": "Nurse Practitioner, Women's Health"}]


def rec(npi, state="ZZ", taxonomies=OBGYN, credential="MD"):
    return {"number": npi, "taxonomies": taxonomies,
            "basic": {"first_name": "Testa", "last_name": "Fakename", "credential": credential},
            "addresses": [{"address_purpose": "LOCATION", "state": state,
                           "telephone_number": "000-000-0000"}]}


def run(results, name="Dr. Testa Fakename, MD", state="ZZ"):
    with mock.patch.object(nm, "query_nppes_registry", return_value=results):
        return nm.match_provider_to_npi(name, state)


class TieAndScoreRules(unittest.TestCase):
    def test_tie_at_top_is_not_resolved_by_order(self):
        for order in ([rec("1000000001"), rec("1000000002")],
                      [rec("1000000002"), rec("1000000001")]):
            out = run(order)
            self.assertIsNone(out["npi"])
            self.assertTrue(out["match_tie"])
            self.assertEqual(out["match_rival_count"], 1)
            self.assertEqual(out["match_score"], 5)
            self.assertIn("Tie", out["match_status"])

    def test_three_way_tie_counts_rivals(self):
        out = run([rec(str(1000000001 + i)) for i in range(3)])
        self.assertIsNone(out["npi"])
        self.assertEqual(out["match_rival_count"], 2)

    def test_lower_scored_rival_does_not_block_unique_best(self):
        out = run([rec("1000000009", state="YY", taxonomies=FAMILY), rec("1000000001")])
        self.assertEqual(out["npi"], "1000000001")
        self.assertFalse(out["match_tie"])
        self.assertEqual(out["match_rival_count"], 0)
        self.assertEqual(out["match_score"], 5)

    def test_name_only_score_zero_refused(self):
        out = run([rec("1000000001", state="YY", taxonomies=FAMILY)])
        self.assertIsNone(out["npi"])
        self.assertEqual(out["match_score"], 0)
        self.assertIn("Refused", out["match_status"])

    def test_name_only_score_zero_tie_refused(self):
        out = run([rec("1000000001", state="YY", taxonomies=FAMILY),
                   rec("1000000002", state="YY", taxonomies=FAMILY)])
        self.assertIsNone(out["npi"])

    def test_single_candidate_accepted_with_quality_columns(self):
        out = run([rec("1000000001")])
        self.assertEqual(out["npi"], "1000000001")
        self.assertEqual((out["match_score"], out["match_tie"], out["match_rival_count"]),
                         (5, False, 0))

    def test_empty_candidates(self):
        out = run([])
        self.assertIsNone(out["npi"])

    def test_only_midlevel_candidates(self):
        out = run([rec("1000000001", taxonomies=NP)])
        self.assertIsNone(out["npi"])

    def test_nan_name_and_state(self):
        with mock.patch.object(nm, "query_nppes_registry", return_value=[rec("1000000001")]):
            out = nm.match_provider_to_npi(float("nan"), None)
        self.assertIsNone(out["npi"])

    def test_nan_state_does_not_crash_scoring(self):
        r = rec("1000000001")
        r["addresses"][0]["state"] = ""
        out = run([r], state=None)
        # specialty only (score 2) is not name-only, so it is accepted
        self.assertEqual(out["match_score"], 2)
        self.assertFalse(math.isnan(out["match_score"]))

    def test_invariant_accepted_implies_unique_positive_score(self):
        cases = [[rec("1000000001")], [rec("1000000001"), rec("1000000002")],
                 [rec("1000000001", state="YY", taxonomies=FAMILY)], []]
        for c in cases:
            out = run(c)
            if out["npi"] is not None:
                self.assertGreater(out["match_score"], 0)
                self.assertFalse(out["match_tie"])


if __name__ == "__main__":
    unittest.main()
