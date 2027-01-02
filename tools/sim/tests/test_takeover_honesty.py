"""Tests for the V2_BattleCmd_Takeover.lua Honesty Gate (`tools.sim.takeover_honesty`)."""

from __future__ import annotations

import unittest

from tools.sim import takeover_honesty as th


class TakeoverHonestyTest(unittest.TestCase):
    def test_all_takeover_switches_discovered_and_classified(self) -> None:
        discovered = th.discover_takeover_switches()
        manifest = th.load_manifest()
        unclassified, _, stale = th.evaluate_honesty(discovered, manifest)
        self.assertGreaterEqual(len(discovered), 62, f"Expected >=62 switched-off steps, found {len(discovered)}")
        self.assertEqual(unclassified, [], f"Takeover switches missing from manifest: {unclassified}")
        self.assertEqual(stale, [], f"Stale manifest entries no longer in Takeover: {stale}")

    def test_every_replaced_symbol_exists_in_commander_source(self) -> None:
        manifest = th.load_manifest()
        missing = th.find_missing_replaced_symbols(manifest)
        self.assertEqual(missing, [], f"Replaced symbols not found in live source: {missing}")

    def test_every_on_purpose_entry_cites_documented_source(self) -> None:
        manifest = th.load_manifest()
        undocumented = th.find_undocumented_on_purpose(manifest)
        self.assertEqual(undocumented, [], f"on_purpose entries missing documented_source: {undocumented}")

    def test_honesty_guard_rejects_unlisted_switch(self) -> None:
        discovered = th.discover_takeover_switches()
        manifest = th.load_manifest()
        tampered = set(discovered) | {"om_HypotheticalSilentSwitch"}
        unclassified, _, _ = th.evaluate_honesty(tampered, manifest)
        self.assertIn("om_HypotheticalSilentSwitch", unclassified)
        code, _ = th.run_gate(strict=False, manifest=manifest, discovered=tampered)
        self.assertEqual(code, 1)

    def test_strict_gate_fails_while_unreplaced_steps_exist_and_passes_when_cleared(self) -> None:
        discovered = th.discover_takeover_switches()
        manifest = th.load_manifest()
        _, unreplaced, _ = th.evaluate_honesty(discovered, manifest)
        code, lines = th.run_gate(strict=True, manifest=manifest, discovered=discovered)
        if unreplaced:
            self.assertEqual(code, 1, "Strict gate must stay RED until every unreplaced step is resolved")
            self.assertTrue(any("STRICT GATE FAILED" in line for line in lines))
        else:
            self.assertEqual(code, 0, f"Strict gate should pass with 0 unreplaced steps: {lines}")

        cleared = {
            k: (
                {
                    **v,
                    "status": "on_purpose",
                    "documented_source": "synthetic test clearance",
                }
                if v.get("status") == "unreplaced_gap"
                else v
            )
            for k, v in manifest.items()
        }
        cleared_code, _ = th.run_gate(strict=True, manifest=cleared, discovered=discovered)
        self.assertEqual(cleared_code, 0)


if __name__ == "__main__":
    unittest.main()
