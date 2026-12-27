"""The verdict must be able to fail: each kind of trouble, one at a time.   python3 -m unittest scripts/test_soak.py"""
import copy
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent))
import soak

GOOD = dict(stuck="", panels=70, settings=50, guides=18, news=18, reads=18, launches=3, notShown=0, notClosed=0, wrongHeight=0, closeCalls=0,
            emptyReads=0, launchFailures=0, windowsLeft=0, slowestOpenS=0.1, slowestReadS=1.4, slowestQuitS=0.1,
            samples=[dict(t=i, memoryMB=50 + min(i, 8), threads=9, files=5, ports=205) for i in range(24)])


class Verdict(unittest.TestCase):
    def wrong(self, **change):
        return soak.verdict({**copy.deepcopy(GOOD), **change})

    def test_a_good_run_passes(self):
        self.assertEqual(self.wrong(), [])

    def test_a_hang_and_no_result_fail(self):
        self.assertIn("hung", self.wrong(stuck="panel")[0])
        self.assertEqual(soak.verdict({"error": "exit 139"}), ["it gave no result"])

    def test_each_thing_that_went_wrong_fails(self):
        for k in soak.COUNTS:
            self.assertEqual(len(self.wrong(**{k: 1})), 1, k)
        for k, most in soak.SLOWEST.items():
            self.assertEqual(len(self.wrong(**{k: most + 0.1})), 1, k)

    def test_too_little_work_fails(self):
        for k in ("panels", "settings", "guides", "news", "reads", "launches"):
            self.assertEqual(len(self.wrong(**{k: 1})), 1, k)
        self.assertEqual(self.wrong(samples=GOOD["samples"][:3]), ["too few measurements"])

    def test_steady_growth_fails_and_a_spike_does_not(self):
        for k, most in soak.GROWTH.items():
            rising = [{**s, k: s[k] + i * most / 6} for i, s in enumerate(GOOD["samples"])]
            self.assertEqual(len(self.wrong(samples=rising)), 1, k)
            spike = [{**s, k: s[k] + (most * 9 if i == 20 else 0)} for i, s in enumerate(GOOD["samples"])]
            self.assertEqual(self.wrong(samples=spike), [], k)


class Outside(unittest.TestCase):
    def fake(self, body):
        f = Path(self.tmp.name) / "Spill"
        f.write_text("#!/bin/sh\n" + body)
        f.chmod(0o755)
        return f

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def test_a_program_that_dies_or_never_answers_fails(self):
        self.assertTrue(soak.verdict(soak.soak(self.fake("kill -SEGV $$"), dict(os.environ), 1, 1)))
        with mock.patch.object(soak.subprocess, "run", side_effect=subprocess.TimeoutExpired("x", 1)):
            self.assertIn("hung", soak.verdict(soak.soak(Path("x"), {}, 1, 1))[0])

    def test_wrong_answers_on_the_command_line_fail(self):
        work = Path(self.tmp.name)
        bad = " ".join(soak.commands(self.fake('[ "$1" = render ] && { echo $$ > "$2"; exit 0; }; echo "{}"; exit 0'), dict(os.environ), work, 2))
        for what in ("not JSON", "nonsense` ended with 0", "different pictures"):
            self.assertIn(what, bad)

    def test_only_new_crash_reports_count(self):
        d = Path(self.tmp.name)
        (d / "Spill-old.ips").write_text("")
        os.utime(d / "Spill-old.ips", (1, 1))
        now = time.time() - 1
        (d / "Spill-new.ips").write_text("")
        (d / "Other-new.ips").write_text("")
        with mock.patch.object(soak, "REPORTS", [d]):
            self.assertEqual(soak.crashes(now), ["Spill-new.ips"])


if __name__ == "__main__":
    unittest.main()
