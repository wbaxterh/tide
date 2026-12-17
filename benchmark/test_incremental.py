"""Run from benchmark/ with python -B -m unittest test_incremental."""
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import finance
import incremental


class EditTests(unittest.TestCase):
    def test_narrow_mode_forbids_edits_to_omitted_context(self):
        src = "summary\n" + "a\n" * 4 + "outside\n"
        prompt = incremental.prompt("tide", src, "request", "design", narrow=True)
        self.assertNotIn("outside", prompt)
        edit = "@@ 6:6\nchanged\n"
        self.assertIn("changed", incremental.apply(src, edit))
        with self.assertRaises(ValueError):
            incremental.apply(src, edit, narrow=True)

    def test_coordinates_refer_to_original_even_when_edit_lengths_change(self):
        src = "summary\nsecond\nthird\nfourth\n"
        changes = "@@ 1:2\nfirst\n@@ 4:4\nlast\nextra\n"
        self.assertEqual(incremental.apply(src, changes), "first\nthird\nlast\nextra\n")

    def test_rejects_gaps_overlap_and_invalid_coordinates(self):
        src = "summary\n" + "unrelated\n" * 30 + "balance\n"
        for edit in ("@@ 1:32\nx\n", "@@ 1:2\nx\n@@ 2:3\ny\n", "@@ 0:1\nx\n",
                     "@@ 3:2\nx\n", "@@ 1:99999999999\nx\n", "no edits"):
            with self.subTest(edit=edit), self.assertRaises(ValueError):
                incremental.apply(src, edit)

    def test_candidate_must_match_reconstructed_answer(self):
        with TemporaryDirectory() as tmp:
            base, change = Path(tmp) / "base", Path(tmp) / "change"
            base.mkdir()
            change.mkdir()
            (base / "App.tsx").write_text("summary\n")
            (change / "App.tsx").write_text("@@ 1:1\nchanged\n")
            candidate = finance.materialize(change, "expo", write=True)
            (candidate / "App.tsx").write_text("edited\n")
            with self.assertRaises(RuntimeError):
                finance.materialize(change, "expo")
            self.assertEqual((base / "App.tsx").read_text(), "summary\n")
