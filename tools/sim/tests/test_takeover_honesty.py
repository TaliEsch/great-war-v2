"""Tests for the V2_BattleCmd_Takeover.lua Honesty Gate (`tools.sim.takeover_honesty`)."""

from __future__ import annotations

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from tools.sim import takeover_honesty as th


class TakeoverHonestyTest(unittest.TestCase):
    def test_runtime_mutations_match_declared_hooks_and_manifest(self) -> None:
        discovery = th.discover_takeover_state()
        manifest = th.load_manifest()
        self.assertEqual(
            discovery.mutated_hooks,
            discovery.declared_hooks,
            "Runtime stock-table mutations must match Takeover.hook_keys() 1-to-1",
        )
        self.assertGreaterEqual(len(discovery.switches), 63)
        self.assertEqual(th.find_invalid_statuses(manifest), [])
        unclassified, _, stale = th.evaluate_honesty(discovery.switches, manifest)
        self.assertEqual(unclassified, [], f"Takeover switches missing from manifest: {unclassified}")
        self.assertEqual(stale, [], f"Stale manifest entries no longer in Takeover: {stale}")

    def test_unlisted_live_runtime_mutation_fails_gate(self) -> None:
        tampered_disc = th.discover_takeover_state(
            extra_lua=(
                "DefenseManager.SilentUntrackedHook = function() end; "
                "DefenseManager.AllocateTrenches = false; "
                "PreBattleManager.SpawnAsset = nil; "
                "AIData.SilentNewFlag = false; "
                "AIData.IsNotHistorical = nil"
            )
        )
        self.assertIn("dm_SilentUntrackedHook", tampered_disc.mutated_hooks)
        self.assertIn("dm_AllocateTrenches", tampered_disc.mutated_hooks)
        self.assertIn("pbm_SpawnAsset", tampered_disc.mutated_hooks)
        self.assertIn("aidata_SilentNewFlag", tampered_disc.switches)
        self.assertIn("aidata_IsNotHistorical", tampered_disc.switches)
        code, lines = th.run_gate(strict=False, discovery=tampered_disc)
        self.assertEqual(code, 1)
        joined = "\n".join(lines)
        self.assertIn("dm_SilentUntrackedHook", joined)
        self.assertIn("pbm_SpawnAsset", joined)
        self.assertIn("aidata_SilentNewFlag", joined)
        self.assertIn("aidata_IsNotHistorical", joined)

    def test_every_replaced_symbol_defined_outside_comments(self) -> None:
        manifest = th.load_manifest()
        missing = th.find_missing_replaced_symbols(manifest)
        self.assertEqual(missing, [], f"Replaced symbols not defined in live source: {missing}")

        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            (tmp_dir / "Sample.lua").write_text(
                "-- local comment_only = 1\n"
                "--[[ function block_comment_fn() end ]]\n"
                "local M = {}\n"
                "function M.real_fn(x)\n"
                "    if eq_only == nil then return x end\n"
                "end\n"
                "return M\n",
                encoding="utf-8",
            )
            sample = {
                "ok_sym": {"status": "replaced", "our_location": "Sample.lua:real_fn"},
                "empty_sym": {"status": "replaced", "our_location": "Sample.lua:"},
                "empty_file": {"status": "replaced", "our_location": ":real_fn"},
                "missing_file": {"status": "replaced", "our_location": "NoSuch.lua:real_fn"},
                "comment_sym": {"status": "replaced", "our_location": "Sample.lua:comment_only"},
                "block_sym": {"status": "replaced", "our_location": "Sample.lua:block_comment_fn"},
                "eq_sym": {"status": "replaced", "our_location": "Sample.lua:eq_only"},
            }
            bad = th.find_missing_replaced_symbols(sample, commander_dir=tmp_dir)
            joined = "\n".join(bad)
            self.assertNotIn("ok_sym", joined)
            for key in ("empty_sym", "empty_file", "missing_file", "comment_sym", "block_sym", "eq_sym"):
                self.assertIn(key, joined)

    def test_every_on_purpose_entry_cites_documented_source(self) -> None:
        manifest = th.load_manifest()
        self.assertEqual(th.find_undocumented_on_purpose(manifest), [])

        bad_manifest = {
            **manifest,
            "pbm_Supplement": {**manifest["pbm_Supplement"], "documented_source": "   "},
        }
        code, lines = th.run_gate(strict=False, manifest=bad_manifest, discovered=th.discover_takeover_switches())
        self.assertEqual(code, 1)
        self.assertTrue(any("Undocumented on_purpose" in line for line in lines))

    def test_stale_invalid_status_and_unclassified_fail_gate(self) -> None:
        discovered = th.discover_takeover_switches()
        manifest = th.load_manifest()

        stale_manifest = {**manifest, "om_StaleDeletedHook": {"status": "unreplaced_gap", "reason": "stale"}}
        code_stale, lines_stale = th.run_gate(strict=False, manifest=stale_manifest, discovered=discovered)
        self.assertEqual(code_stale, 1)
        self.assertTrue(any("Stale manifest entries" in line for line in lines_stale))

        bad_status_manifest = {**manifest, "pbm_Init": {**manifest["pbm_Init"], "status": "replaced_typo"}}
        code_bad, lines_bad = th.run_gate(strict=False, manifest=bad_status_manifest, discovered=discovered)
        self.assertEqual(code_bad, 1)
        self.assertTrue(any("Invalid manifest statuses" in line for line in lines_bad))

        tampered = set(discovered) | {"om_HypotheticalSilentSwitch"}
        code_uncl, lines_uncl = th.run_gate(strict=False, manifest=manifest, discovered=tampered)
        self.assertEqual(code_uncl, 1)
        self.assertTrue(any("Unclassified Takeover switches" in line for line in lines_uncl))

    def test_strict_gate_fails_on_unreplaced_or_partial_gaps_and_passes_when_cleared(self) -> None:
        discovered = th.discover_takeover_switches()
        manifest = th.load_manifest()
        _, unreplaced, _ = th.evaluate_honesty(discovered, manifest)
        open_partials = th.find_open_partial_gaps(discovered, manifest)
        code, lines = th.run_gate(strict=True, manifest=manifest, discovered=discovered)
        if unreplaced or open_partials:
            self.assertEqual(code, 1, "Strict gate must stay RED until every unreplaced and partial gap is closed")
            self.assertTrue(any("STRICT GATE FAILED" in line for line in lines))
        else:
            self.assertEqual(code, 0, f"Strict gate should pass with 0 gaps: {lines}")

        # Clearing only unreplaced_gap while partial_gaps remain must STILL fail --strict.
        only_unreplaced_cleared = {
            k: (
                {**v, "status": "on_purpose", "documented_source": "synthetic test clearance"}
                if v.get("status") == "unreplaced_gap"
                else v
            )
            for k, v in manifest.items()
        }
        partial_code, partial_lines = th.run_gate(strict=True, manifest=only_unreplaced_cleared, discovered=discovered)
        if open_partials:
            self.assertEqual(partial_code, 1)
            self.assertTrue(any("partial_gaps" in line for line in partial_lines))

        # Clearing both unreplaced_gap and partial_gaps passes --strict.
        fully_cleared = {
            k: {**v, "partial_gaps": []} if v.get("status") == "replaced" else v
            for k, v in only_unreplaced_cleared.items()
        }
        cleared_code, _ = th.run_gate(strict=True, manifest=fully_cleared, discovered=discovered)
        self.assertEqual(cleared_code, 0)

    def test_cli_main_exit_codes(self) -> None:
        buf_out, buf_err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(buf_out), contextlib.redirect_stderr(buf_err):
            rc_default = th.main([])
        self.assertEqual(rc_default, 0)
        self.assertIn("OK:", buf_out.getvalue())

        buf_out2, buf_err2 = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(buf_out2), contextlib.redirect_stderr(buf_err2):
            rc_strict = th.main(["--strict"])
        self.assertEqual(rc_strict, 1)
        self.assertIn("STRICT GATE FAILED", buf_err2.getvalue())


if __name__ == "__main__":
    unittest.main()
