"""Exercise the supervised route using only generated images and mocked helpers."""

import fcntl
import hashlib
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

from PIL import Image

from tools.twwf.tests import registered

SCRIPT = Path(__file__).resolve().parents[2] / "runner/game-replay"


class Replay(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.host = Path(scratch.name).resolve()
        self.evidence = self.host / "play-evidence"
        self.run_dir = self.evidence / "P99b"
        self.evidence.mkdir(mode=0o700)
        self.run_dir.mkdir(mode=0o700)
        self.phase = self.run_dir / "phase.log"
        self.phase.touch(mode=0o600)
        self.replay = runpy.run_path(str(SCRIPT))["replay"]
        self.env = self.replay.__globals__
        self.image = Image.new("RGB", self.env["SIZE"], "gray")
        for left, top, right, _ in self.env["CAMPAIGN_TEXT"]:
            self.image.paste("white", (left, top, right, top + 2))
        self.call = self.env["call"]
        self.commands = Mock(side_effect=self.fake)
        self.env.update(HOST=self.host, EVIDENCE=self.evidence, call=self.commands, time=Mock(), log=Mock())
        self.env["time"].monotonic.return_value = 0
        self.lock = self.enterContext((self.host / "game.lock").open("wb"))
        fcntl.flock(self.lock, fcntl.LOCK_EX)
        for name in (".game-run-active", ".game-session-snapshot.ok"):
            (self.host / name).touch()
        self.second = self.host / "tester2"
        self.second.mkdir(mode=0o700)
        self.run2 = self.second / "P99b"
        self.run2.mkdir(mode=0o700)
        (self.run2 / "phase.log").touch(mode=0o600)
        for ref in self.env["DIGESTS"]:
            root = self.second if self.env["second_reference"](ref) else self.evidence
            path = root / (ref + ".png")
            path.parent.mkdir(exist_ok=True)
            self.image.save(path)
            self.env["DIGESTS"][ref] = hashlib.sha256(path.read_bytes()).hexdigest()

    def fake(self, tool, *args):
        if tool == Path.home() / "setup/copy2.sh":
            self.assertEqual(args[-1], "P99b")
            if args[0] != "shot":
                return
            self.assertEqual(args[1].parent, self.run2)
            tool, args = "game-shot", args[1:]
        if tool == "game-shot":
            with args[0].open("xb") as stream:
                self.image.save(stream, format="PNG")

    def inputs(self):
        return [entry for entry in self.commands.call_args_list if entry.args[0] in ("game-key", "game-click")]

    def clear_attempts(self, route):
        frames = list(self.run_dir.glob(f"auto-{route}-1*.png"))
        self.assertEqual(len(frames), 5)
        for frame in frames:
            frame.unlink()

    def test_second_helpers_never_start_or_cross_seats(self):
        for route in ("river-manager", "river-map", "river-late", "river-infantry"):
            self.assertEqual(self.env["main"](["game-replay", "P99b", route]), 0)
        points = [(88, 40), (130, 369), (360, 293), (971, 572), (971, 572), (813, 665), (334, 234), (230, 278)]
        actions = []
        for command in self.commands.call_args_list:
            self.assertEqual(command.args[0], Path.home() / "setup/copy2.sh")
            if command.args[1] != "shot":
                actions.append(command.args[1:])
        self.assertEqual(actions, [(tool, str(x), str(y), "P99b") for x, y in points for tool in ("move", "click")])
        self.assertFalse(list(self.run_dir.glob("*.png")))

    def test_unavailable_hands_back_before_a_helper_but_changed_or_linked_is_error(self):
        path = self.second / "P254d/19_player_inf.png"
        args = ["game-replay", "P99b", "river-infantry"]
        path.unlink()
        self.assertEqual(self.env["main"](args), 1)
        path.write_bytes(b"changed")
        self.assertEqual(self.env["main"](args), 3)
        path.unlink()
        path.symlink_to("absent")
        self.assertEqual(self.env["main"](args), 3)
        self.commands.assert_not_called()

    def test_exact_replica_only_after_absence(self):
        for name, alt in self.env["REPLICAS"].items():
            primary = self.evidence / (name + ".png")
            replica = self.evidence / (alt + ".png")
            replica.parent.mkdir(exist_ok=True)
            self.image.save(replica)
            primary.write_bytes(b"changed")
            with self.assertRaises(ValueError):
                self.env["recorded"](name)
            primary.unlink()
            self.assertEqual(self.env["recorded"](name), self.image)
            replica.write_bytes(b"changed")
            with self.assertRaises(ValueError):
                self.env["recorded"](name)

    def test_river_offset_is_title_only_not_an_early_war_substitute(self):
        key = "P283a/auto-river-map-5-try5"
        path = self.second / (key + ".png")
        changed = Image.new("RGB", self.image.size, "black")
        changed.save(path)
        self.env["DIGESTS"][key] = hashlib.sha256(path.read_bytes()).hexdigest()
        steps, _ = self.env["references_for"]("P99b", "river-late", None)
        shifted = self.image.copy()
        shifted.paste("black", self.env["RIVER_TITLE"])
        for step, (normal, alternate) in steps:
            self.assertEqual(normal, self.image)
            self.assertEqual(alternate, shifted)
            self.assertFalse(self.env["matches"](step, normal, shifted))
            self.assertTrue(self.env["matches"](step, alternate, shifted))
            for box, _ in step.regions[1:]:
                wrong = shifted.copy()
                wrong.paste("black", box)
                self.assertFalse(self.env["matches"](step, alternate, wrong))

    def test_repeat_after_full_and_interrupted_series(self):
        for folder, route in ((self.run2, "river-manager"), (self.run_dir, "manager")):
            self.assertEqual(self.replay("P99b", route), 0)
            first = folder / f"auto-{route}-1.png"
            original = first.read_bytes()
            self.assertEqual(self.replay("P99b", route), 0)
            self.assertTrue((folder / f"auto-{route}-run2-1.png").is_file())
            interrupted = folder / f"auto-{route}-run9-3-try2-full.png"
            interrupted.write_bytes(b"retained")
            self.assertEqual(self.replay("P99b", route), 0)
            self.assertTrue((folder / f"auto-{route}-run10-1.png").is_file())
            self.assertEqual(interrupted.read_bytes(), b"retained")
            self.assertEqual(first.read_bytes(), original)

    def test_second_abort_after_motion_or_label_mismatch(self):
        def interrupted(tool, *args):
            if args[0] == "move":
                (self.run2 / "phase.log").write_text("STOP\n")
            self.fake(tool, *args)

        self.commands.side_effect = interrupted
        self.assertEqual(self.env["main"](["game-replay", "P99b", "river-infantry"]), 3)
        self.assertEqual([item.args[1] for item in self.commands.call_args_list], ["shot", "move"])
        self.commands.reset_mock(side_effect=True)
        self.commands.side_effect = self.fake
        (self.run2 / "phase.log").write_bytes(b"")
        self.image.paste("black", (860, 557, 917, 575))
        self.assertEqual(self.replay("P99b", "river-late"), 1)
        self.assertTrue(all(item.args[1] == "shot" for item in self.commands.call_args_list))

    def test_may_hovers_clicks_and_hands_back_before_begin(self):
        for route in ("may-allied", "may-elite", "may-central"):
            self.assertEqual(self.env["main"](["game-replay", "P99b", route]), 0)
        points = [(130, 190), (380, 225), (1034, 510), *[(1122, 572)] * 3, (130, 190), (638, 228), (1047, 514)]
        self.assertEqual(
            self.inputs(), [call("game-click", *args, str(x), str(y)) for x, y in points for args in [("--hover",), ()]]
        )

    def test_quit_without_save_and_hand_back_before_desktop(self):
        self.assertEqual(self.replay("P99b", "campaign-quit-no-save"), 0)
        self.assertEqual(self.replay("P99b", "campaign-exit-dialog"), 0)
        points = [(640, 485), (413, 406), (264, 39)]
        expected = [call("game-click", *args, str(x), str(y)) for x, y in points for args in [("--hover",), ()]]
        self.assertEqual(self.inputs(), [*expected, call("game-click", "--hover", "526", "406")])
        self.assertTrue((self.run_dir / "auto-campaign-exit-dialog-4.png").is_file())

    def test_road_fork_and_deployment_gear_stop_for_inspection(self):
        for route in ("fork-infantry", "fork-roster", "river-pause"):
            self.assertEqual(self.replay("P99b", route), 0)
        points = [(814, 662), (334, 234), (260, 278), (334, 234), (260, 278), (16, 15)]
        expected = [(cmd, str(x), str(y), "P99b") for x, y in points for cmd in ("move", "click")]
        self.assertEqual([c.args[1:] for c in self.commands.call_args_list if c.args[1] != "shot"], expected)
        self.assertFalse(self.inputs())

    def test_missing_menu_tooltip_stops_before_gear_click(self):
        self.image.paste("black", (75, 81, 129, 105))
        self.assertEqual(self.replay("P99b", "river-pause"), 1)
        actions = [c.args[1:] for c in self.commands.call_args_list if c.args[1] != "shot"]
        self.assertEqual(actions, [("move", "16", "15", "P99b")])

    def test_river_quit_and_desktop_use_different_confirmations(self):
        for route in ("river-quit", "river-back", "river-exit-dialog"):
            self.assertEqual(self.replay("P99b", route), 0)
        actions = [entry.args[1:] for entry in self.commands.call_args_list if entry.args[1] != "shot"]
        points = [(639, 421), (526, 406), (418, 662), (264, 39)]
        expected = [(cmd, str(x), str(y), "P99b") for x, y in points for cmd in ("move", "click")]
        self.assertEqual(actions, [*expected, ("move", "526", "406", "P99b")])
        self.assertFalse(self.inputs())

    def test_wrong_dialog_label_refuses_confirmation_even_after_first_click(self):
        for route, box in (
            ("campaign-quit-no-save", (590, 394, 688, 418)),
            ("river-quit", (506, 394, 545, 417)),
            ("river-exit-dialog", (462, 342, 817, 366)),
            ("campaign-exit-dialog", (598, 303, 682, 324)),
        ):
            self.commands.reset_mock()
            image = self.image.copy()
            self.image.paste("black", box)
            self.assertEqual(self.replay("P99b", route), 1)
            self.image = image
            clicks = [c for c in self.commands.call_args_list if c.args[0] == "game-click" or c.args[1:2] == ("click",)]
            self.assertEqual(len(clicks), 1 if route.startswith("river-") else 2, route)

    def test_manual_list_ignores_disabled_continue_but_not_load_different_game(self):
        for step in self.env["ROUTES"]["manual-list"][4:6]:
            changed = self.image.copy()
            changed.paste("black", (925, 581, 1063, 606))
            self.assertTrue(self.env["matches"](step, self.image, changed))
            changed.paste("black", (961, 657, 1103, 683))
            self.assertFalse(self.env["matches"](step, self.image, changed))

    def test_manual_ready_requires_campaign_surround_and_continue_not_tip(self):
        self.image.paste("black", (0, 0, 1280, 630))
        for box in ((939, 663, 980, 697), (1007, 644, 1250, 695)):
            original = self.image.copy()
            self.image.paste("black", box)
            self.assertEqual(self.replay("P99b", "manual-ready"), 1)
            self.clear_attempts("manual-ready")
            self.image = original
        self.assertFalse(self.inputs())
        self.assertEqual(self.replay("P99b", "manual-ready"), 0)
        self.assertEqual(self.inputs(), [call("game-click", "1125", "683")])

    def test_manual_list_never_selects_or_loads_a_save(self):
        self.assertEqual(self.replay("P99b", "manual-list"), 0)
        points = [(130, 190), (905, 225), (1030, 670)]
        expected = [call("game-click", *args, str(x), str(y)) for x, y in points for args in [("--hover",), ()]]
        self.assertEqual(self.inputs(), expected)
        self.assertTrue((self.run_dir / "auto-manual-list-7.png").is_file())

    def test_manual_list_stops_on_changed_campaign_panel_before_load_different(self):
        self.image.paste("black", (955, 145, 1107, 172))
        self.assertEqual(self.replay("P99b", "manual-list"), 1)
        self.assertEqual(len(self.inputs()), 4)
        self.assertEqual(self.inputs()[-1], call("game-click", "905", "225"))

    def test_shift_then_match_sends_once(self):
        def shifted(tool, *args):
            if tool == "game-shot":
                colour = "white" if args[0].stem in {"auto-manager-1", "auto-manager-1-try2"} else "gray"
                self.image.paste(colour, (65, 30, 130, 50))
            self.fake(tool, *args)

        self.commands.side_effect = shifted
        self.assertEqual(self.replay("P99b", "manager"), 0)
        self.assertEqual(self.inputs(), [call("game-click", "97", "40")])
        self.assertTrue((self.run_dir / "auto-manager-1-try3.png").is_file())
        self.env["time"].sleep.assert_has_calls([call(2), call(4), call(1.5)])

    def test_main_menu_campaign(self):
        start = "game-replay P99b campaign --side allied --year 1916 --difficulty "
        main = self.env["main"]
        with patch("sys.stderr"):
            for command in (start, start + "elite", start.replace("1916", "1914") + "trainee"):
                self.assertEqual(main(command.split()), 2)
        self.commands.assert_not_called()
        self.assertEqual(main((start + "soldier").split()), 0)
        self.assertEqual([item.args for item in self.inputs()], [s.action for s in self.env["ROUTES"]["soldier"][1:]])
        self.assertEqual(self.env["campaign"]("allied", "1916", "trainee"), self.env["ROUTES"]["campaign"][1:])

    def test_movie_and_mist_are_not_the_selection(self):
        step = self.env["YEARS"]["allied", "1916"]
        match = self.env["matches"]
        view = self.image.copy()
        view.paste("white", self.env["MOVIE"])
        for left, top, right, bottom in self.env["CAMPAIGN_TEXT"]:
            view.paste("black", (left, top + 2, right, bottom))
        self.assertTrue(match(step, self.image, view))
        for box in self.env["CAMPAIGN_TEXT"]:
            missing = view.copy()
            missing.paste("black", box)
            self.assertFalse(match(step, self.image, missing))
            self.assertFalse(match(step, missing, self.image))
            self.assertFalse(match(step, missing, missing))

    def test_ai_handoff_requires_exact_run_and_pin(self):
        main = self.env["main"]
        args = ["game-replay", "P124b", "ai-year"]
        self.run_dir = self.run_dir.rename(self.evidence / "P124b")
        pin = self.host / ".game-zip-sha256"
        self.assertEqual(main(args), 3)
        pin.write_bytes(b"b" * 64 + b"\n")
        self.assertEqual(main(args), 3)
        pin.write_bytes(self.env["AI_PIN"])
        self.assertEqual(main(["game-replay", "P124", "ai-year"]), 3)
        self.commands.assert_not_called()
        # The AI capture cannot replace the stock year control or its target.
        frame = self.evidence / (self.env["AI_LABEL"] + ".png")
        pristine = self.image.copy()
        pristine.paste("black", (932, 497, 1083, 531))
        pristine.save(frame)
        self.env["DIGESTS"][self.env["AI_LABEL"]] = hashlib.sha256(frame.read_bytes()).hexdigest()
        self.assertEqual(main(args), 0)
        self.assertEqual([c.args for c in self.inputs()], [s.action for s in self.env["ROUTES"]["soldier"][1:4]])
        self.assertTrue((self.run_dir / "auto-ai-year-end.png").is_file())

    def test_ai_only_recognizes_test_label(self):
        self.run_dir = self.run_dir.rename(self.evidence / "P124b")
        (self.host / ".game-zip-sha256").write_bytes(self.env["AI_PIN"])
        label = self.evidence / (self.env["AI_LABEL"] + ".png")
        altered = self.image.copy()
        altered.paste("white", (1005, 563, 1066, 584))
        altered.save(label)
        self.env["DIGESTS"][self.env["AI_LABEL"]] = hashlib.sha256(label.read_bytes()).hexdigest()
        self.assertEqual(self.replay("P124b", "ai-year"), 1)
        self.assertEqual(len(self.inputs()), 2)
        self.image = altered
        self.assertEqual(self.replay("P124b", "campaign", self.env["campaign"]("allied", "1916", "soldier")), 1)
        self.assertEqual(len(self.inputs()), 4)

    def test_central_trainee_only(self):
        start = "game-replay P99b campaign --side central --year 1916 --difficulty "
        main = self.env["main"]
        with patch("sys.stderr"):
            self.assertEqual(main((start + "soldier").split()), 2)
        self.commands.assert_not_called()
        self.assertEqual(main((start + "trainee").split()), 0)
        self.assertEqual(
            self.inputs()[1:],
            [call("game-click", "641", "235"), call("game-click", "1036", "516"), call("game-click", "982", "669")],
        )

    def test_december_starts_allied_without_changing_year(self):
        self.assertEqual(self.env["main"](["game-replay", "P99b", "december"]), 0)
        self.assertEqual(
            self.inputs(),
            [call("game-click", "125", "192"), call("game-click", "380", "245"), call("game-click", "1015", "667")],
        )

    def test_december_requires_default_year(self):
        self.image.paste((148, 148, 148), (933, 505, 995, 526))
        self.assertEqual(self.replay("P99b", "december"), 1)
        self.assertEqual(len(self.inputs()), 2)

    def test_stop_before_begin_on_side_change(self):
        def switch(tool, *args):
            if tool == "game-shot" and args[0].stem.startswith("auto-campaign-4"):
                self.image.paste("white", (946, 131, 1119, 149))
            self.fake(tool, *args)

        self.commands.side_effect = switch
        self.assertEqual(self.replay("P99b", "campaign", self.env["campaign"]("central", "1916", "trainee")), 1)
        self.assertEqual(len(self.inputs()), 3)

    def test_distinguish_core_inside_third_star(self):
        self.image.paste((148, 148, 148), (1106, 539, 1116, 548))
        self.assertEqual(self.replay("P99b", "soldier"), 1)
        self.assertEqual(len(self.inputs()), 3)

    def test_stop_blocks_every_next_helper(self):
        # Guard calls, first capture, input and handoff capture are all interruptible boundaries.
        for nth in range(1, 10):
            self.phase.write_bytes(b"NONSTOP STOPPED _STOP CRASHSERVER=disabled\n")
            self.commands.reset_mock()

            def abort(tool, *args, target=nth):
                self.fake(tool, *args)
                if self.commands.call_count == target:
                    with self.phase.open("ab") as stream:
                        stream.write(b"12:00 [STOP]\nlate text\n")

            self.commands.side_effect = abort
            self.assertEqual(self.env["main"](["game-replay", "P99b", "manager"]), 3)
            self.assertEqual(self.commands.call_count, nth)
            for frame in self.run_dir.glob("*.png"):
                frame.unlink()

    def interrupt_fade(self, report):
        self.env["time"].sleep.side_effect = lambda _: self.phase.write_bytes(report)
        with self.assertRaises(ValueError):
            self.replay("P99b", "briefing")
        self.assertEqual(self.commands.call_args.args[0], "game-click")
        self.assertEqual(len(self.inputs()), 1)

    def test_crash_during_fade(self):
        self.interrupt_fade(b"00:06:45 CRASH dialog\nnext line")

    def test_stop_during_fade(self):
        self.interrupt_fade(b"STOP\n")

    def test_stop_before_first_action_and_phase_integrity(self):
        for content in (b"STOP", b"Crashed!", b"post-crash", b"x" * (self.env["PHASE_LIMIT"] + 1)):
            self.phase.write_bytes(content)
            self.assertEqual(self.env["main"](["game-replay", "P99b", "manager"]), 3)
        self.phase.write_bytes(b"one")
        play = self.env["Playback"](self.run_dir)
        play.check()
        self.phase.write_bytes(b"one two")
        play.check()
        self.phase.write_bytes(b"one")
        with self.assertRaises(ValueError):
            play.check()
        self.phase.write_bytes(b"one two")
        old = self.phase.rename(self.run_dir / "moved")
        self.phase.touch(mode=0o600)
        self.phase.write_bytes(old.read_bytes())
        with self.assertRaises(ValueError):
            play.check()
        self.phase.unlink()
        self.phase.symlink_to(old)
        self.assertEqual(self.env["main"](["game-replay", "P99b", "manager"]), 3)
        self.commands.assert_not_called()

    def test_checkpoint(self):
        self.assertEqual(self.replay("P99b", "front"), 0)
        self.assertEqual(
            self.inputs(),
            [
                call("game-click", "1098", "369"),
                call("game-click", "964", "429"),
                call("game-click", "1114", "364", "right"),
            ],
        )
        self.assertTrue((self.run_dir / "auto-front-end.png").is_file())

        # A competing writer takes the chosen series after enumeration.
        def racing(directory, route):
            self.assertEqual((directory, route), (self.run_dir, "front"))
            (directory / "auto-front-run2-1.png").write_bytes(b"other observer")
            return "auto-front-run2"

        with patch.dict(self.env, next_series=racing), self.assertRaises(FileExistsError):
            self.replay("P99b", "front")
        self.assertEqual(len(self.inputs()), 3)
        self.assertEqual((self.run_dir / "auto-front-run2-1.png").read_bytes(), b"other observer")
        self.assertEqual(self.replay("P99b", "front"), 0)
        self.assertTrue((self.run_dir / "auto-front-run3-end.png").is_file())
        self.assertEqual(self.inputs()[3:], self.inputs()[:3])

    def test_stop_on_wrong_selection_or_missing_target(self):
        for route, box in [
            ("front", (320, 626, 480, 710)),
            ("manager", (65, 30, 130, 50)),
            ("belleau", (920, 420, 1040, 460)),
            ("belleau", (1120, 480, 1200, 520)),
            ("notice", (266, 108, 1014, 530)),
        ]:
            self.image.paste("white", box)
            self.assertEqual(self.replay("P99b", route), 1)
            self.clear_attempts(route)
            self.image.paste("gray", box)
        self.assertFalse(self.inputs())

    def test_return_stops_before_confirmation(self):
        self.assertEqual(self.replay("P99b", "return"), 0)
        self.assertEqual(
            self.inputs(),
            [
                call("game-click", "641", "364"),
                call("game-click", "485", "422"),
                call("game-click", "641", "364", "right"),
            ],
        )

    def test_target_name_on_arrival_and_again_before_fighting(self):
        def wrong_town(tool, *args):
            if tool == "game-shot" and args[0].stem.endswith("-end"):
                self.image.paste("white", (683, 493, 753, 516))
            self.fake(tool, *args)

        self.commands.side_effect = wrong_town
        for route, confirmation in (("front", "may-fight"), ("return", "june-fight")):
            self.image.paste("gray", (683, 493, 753, 516))
            self.commands.reset_mock()
            self.assertEqual(self.replay("P99b", route), 1)
            self.assertEqual(self.replay("P99b", confirmation), 1)
            self.assertEqual(len(self.inputs()), 3)

    def test_loading_quote_is_random_but_continue_is_not(self):
        self.image.paste("white", (0, 0, 1280, 600))
        self.assertEqual(self.replay("P99b", "may-ready"), 0)
        self.image.paste("white", (1007, 644, 1073, 695))
        self.assertEqual(self.replay("P99b", "may-load-map"), 1)
        self.assertEqual(self.inputs(), [call("game-click", "1126", "672")])

    def test_alternate_does_not_skip_date_guard(self):
        (step,) = self.env["ROUTES"]["may-end"]
        path = self.evidence / (step.reference + ".png")
        Image.new("RGB", self.env["SIZE"], "white").save(path)
        self.env["DIGESTS"][step.reference] = hashlib.sha256(path.read_bytes()).hexdigest()
        self.image.paste("white", (1180, 697, 1240, 713))
        self.assertEqual(self.replay("P99b", "may-end"), 1)
        self.assertFalse(self.inputs())
        self.clear_attempts("may-end")
        self.image.paste("gray", (1180, 697, 1240, 713))
        self.assertEqual(self.replay("P99b", "may-end"), 0)
        self.assertEqual(self.inputs(), [call("game-click", "1202", "650")])

    def test_return_checks_date_and_prior_preview(self):
        for box in [(1180, 697, 1240, 713), (522, 337, 581, 421)]:
            self.image.paste("white", box)
            self.assertEqual(self.replay("P99b", "return"), 1)
            self.clear_attempts("return")
            self.image.paste("gray", box)
        self.assertFalse(self.inputs())

    def test_soldier(self):
        self.assertEqual(self.replay("P99b", "soldier"), 0)
        self.assertEqual(len(self.inputs()), 6)
        self.assertEqual(self.inputs()[-2:], [call("game-click", "1121", "572"), call("game-click", "982", "669")])

    def test_stop_at_player_loadout(self):
        for route in ("belleau", "infantry"):
            self.assertEqual(self.replay("P99b", route), 0)
        self.assertEqual(len(self.inputs()), 6)
        self.assertEqual(
            self.inputs()[3:],
            [call("game-click", "802", "660"), call("game-click", "334", "235"), call("game-click", "198", "279")],
        )

    def test_wrong_selection_before_commit(self):
        for route, box in [
            ("campaign", (1005, 563, 1066, 584)),
            ("soldier", (1102, 535, 1120, 551)),
            ("belleau", (323, 351, 535, 438)),
            ("infantry", (32, 177, 92, 237)),
        ]:
            name = self.env["ROUTES"][route][-1].reference
            path = self.evidence / (name + ".png")
            image = self.image.copy()
            image.paste("white", box)
            image.save(path)
            self.env["DIGESTS"][name] = hashlib.sha256(path.read_bytes()).hexdigest()
            self.commands.reset_mock()
            self.assertEqual(self.replay("P99b", route), 1)
            self.assertEqual(len(self.inputs()), len(self.env["ROUTES"][route]) - 1)

    def test_motion_behind_menu_not_over_labels(self):
        matches = self.env["matches"]
        moving = self.image.copy()
        moving.paste((150, 150, 150), (320, 0, 1280, 720))
        for name in ("manual-list", "may-allied", "may-central", "river-manager", "river-map"):
            for step in self.env["ROUTES"][name][:2]:
                self.assertTrue(matches(step, self.image, moving), name)
                for box, _ in step.regions:
                    changed = moving.copy()
                    changed.paste("white", box)
                    self.assertFalse(matches(step, self.image, changed), (name, box))
                self.assertFalse(matches(step, self.image, Image.new("RGB", self.image.size, "black")))

    def test_lists_match_surrounding_dialog_not_changing_content(self):
        panels = self.env["ROUTES"]["manual-list"][4:] + self.env["ROUTES"]["river-manager"][2:]
        for step in panels:
            changed = self.image.copy()
            changed.paste("black", (310, 200, 1080, 500))
            self.assertTrue(self.env["matches"](step, self.image, changed), step.reference)
            for box, _ in step.regions:
                wrong = changed.copy()
                wrong.paste("white", box)
                self.assertFalse(self.env["matches"](step, self.image, wrong), (step.reference, box))

    def test_setup_cannot_mix_reference_seats(self):
        with self.assertRaises(ValueError):
            self.env["point"]("P254d/02_after_esc", "P251d/08_hover_campaign", (88, 40))

    def test_route_targets_and_witnesses_fit(self):
        width, height = self.env["SIZE"]
        for name, steps in self.env["ROUTES"].items():
            for step in steps:
                self.assertIn(step.reference, self.env["DIGESTS"], name)
                for witness in self.env["witnesses_for"](step):
                    self.assertIn(witness, self.env["DIGESTS"], name)
                    self.assertEqual(self.env["second_reference"](witness), name in self.env["RIVER"], name)
                if step.align:
                    self.assertIsNone(step.frame, name)
                    self.assertIsNotNone(step.target, name)
                    for region, limit in step.regions:
                        self.assertIsNotNone(region, name)
                        self.assertIsNotNone(limit, name)
                        self.assertNotIn(region, self.env["CAMPAIGN_TEXT"], name)
                if step.alternate:
                    self.assertIn(step.alternate, self.env["DIGESTS"], name)
                if step.frame is None:
                    self.assertIn(
                        name,
                        (
                            "may-ready",
                            "may-begin",
                            "may-confirm",
                            "quit-battle",
                            "quit-confirm",
                            "campaign-exit-dialog",
                            "may-load-map",
                            "manual-ready",
                            "manual-list",
                            "river-manager",
                            "river-pause",
                            "river-quit",
                            "may-attack-load",
                            "may-attack-units",
                        ),
                    )
                    if name in ("manual-list", "river-manager"):
                        self.assertGreaterEqual(len(step.regions), 3)
                        self.assertIn(
                            step.reference,
                            {
                                "P268a/13_continue_panel",
                                "P268a/14_hover_load_diff",
                                "P268a/15_load_list",
                                "P254d/04_mod_manager",
                            },
                        )
                if step.reference.startswith(("P109g/", "P108t/")):
                    self.assertEqual(len(steps), 1, name)
                if step.action[0] in ("game-click", "hover", "move", "click"):
                    x, y = map(int, step.action[1:3])
                    minimum = int(step.action[0] in ("game-click", "hover"))
                    self.assertTrue(minimum <= x < width and minimum <= y < height, name)
                for (x0, y0, x1, y1), _ in step.regions:
                    self.assertTrue(0 <= x0 < x1 <= width and 0 <= y0 < y1 <= height, name)

    def test_no_offscreen_padding_or_wrong_month(self):
        for route, box in (("may-units", (0, 654, 70, 686)), ("may-end", (1180, 697, 1240, 713))):
            (step,) = self.env["ROUTES"][route]
            changed = self.image.copy()
            changed.paste((136, 136, 136), box)
            self.assertFalse(self.env["matches"](step, self.image, changed), route)

    def test_line_views_are_single_clicks_with_phase_checks(self):
        for prefix, y in (("may", -144), ("line", 0), ("battle", 0)):
            for name, x, h in (
                ("fork", 1112, 206),
                ("joint", 1192, 211),
                ("ridge", 1127, 196),
                ("x", 1191, 188),
                ("west", 1178, 188),
                ("east", 1203, 188),
            ):
                route = f"{prefix}-{name}"
                (step,) = self.env["ROUTES"][route]
                self.assertEqual(step.action, ("game-click", str(x), str(y + h)))
                for box, _ in step.regions:
                    altered = self.image.copy()
                    altered.paste("white", box)
                    self.assertFalse(self.env["matches"](step, self.image, altered))
        self.assertEqual(self.replay("P99b", "line-fork"), 0)
        self.assertEqual([c.args for c in self.inputs()], [("game-click", "1112", "206")])

    def test_registered_attack_routes_are_separate_and_require_each_landmark(self):
        for route, point in (("may-attack-load", (1116, 682)), ("may-attack-units", (20, 670))):
            (step,) = self.env["ROUTES"][route]
            self.assertGreaterEqual(len(step.regions), 6)
            changed = self.image.copy()
            changed.paste("black", (312, 219, 539, 436))  # new map or different ground
            self.assertTrue(self.env["matches"](step, self.image, changed))
            for box, _ in step.regions:
                with self.subTest(route=route, box=box):
                    wrong = changed.copy()
                    wrong.paste("black", box)
                    self.assertFalse(self.env["matches"](step, self.image, wrong))
            self.commands.reset_mock()
            self.assertEqual(self.replay("P99b", route), 0)
            self.assertEqual([c.args for c in self.inputs()], [("game-click", *map(str, point))])

    def test_registered_attack_refuses_an_unlit_continue_or_occupied_slots(self):
        self.image.paste("black", (1077, 670, 1152, 694))
        self.assertEqual(self.replay("P99b", "may-attack-load"), 1)
        self.image.paste("black", (21, 691, 83, 713))
        self.assertEqual(self.replay("P99b", "may-attack-units"), 1)
        self.assertFalse(self.inputs())

    def test_legacy_company_witness(self):
        self.image.paste("black", (709, 234, 751, 273))
        old = self.env["Step"](
            "P109g/10_infantry_placed",
            ("game-click", "640", "130"),
            18,
            7,
            (*self.env["DEPLOY"], ((709, 234, 751, 273), 14)),
        )
        self.assertFalse(self.env["matches"](old, Image.new("RGB", self.env["SIZE"], "gray"), self.image))

    def test_may_begin_requires_visible_label(self):
        self.image.paste("black", (562, 117, 721, 142))
        self.assertEqual(self.replay("P99b", "may-begin"), 1)
        self.assertFalse(self.inputs())

    def test_mid_route(self):
        def change(tool, *args):
            self.fake(tool, *args)
            if tool == "game-click":
                self.image.paste("white", (0, 0, *self.image.size))

        self.commands.side_effect = change
        self.assertEqual(self.replay("P99b", "campaign"), 1)
        self.assertEqual(self.inputs(), [call("game-click", "280", "589")])

    def test_notice_only_sends_space_on_notice(self):
        self.assertEqual(self.replay("P99b", "notice"), 0)
        self.assertEqual(self.inputs(), [call("game-key", "space")])

    def test_already_past_notice_keeps_checkpoint_without_input(self):
        for colour, later in zip(("red", "blue"), self.env["PAST_NOTICE"], strict=True):
            self.image.paste(colour, (0, 0, *self.image.size))
            path = self.evidence / (later.reference + ".png")
            self.image.save(path)
            self.env["DIGESTS"][later.reference] = hashlib.sha256(path.read_bytes()).hexdigest()
            self.assertEqual(self.replay("P99b", "notice"), 0)
            self.env["log"].assert_any_call("auto-notice-1.png", later.reference, "notice already passed; no input")
            for name in ("1", "end"):
                (self.run_dir / f"auto-notice-{name}.png").unlink()
        self.assertFalse(self.inputs())

    def test_local_change_in_thanks_screen(self):
        ref = "P21/auto-notice-1"
        path = self.evidence / (ref + ".png")
        self.image.paste("blue", (0, 0, *self.image.size))
        self.image.save(path)
        self.env["DIGESTS"][ref] = hashlib.sha256(path.read_bytes()).hexdigest()
        self.image.paste("white", (615, 335, 665, 385))
        self.assertEqual(self.replay("P99b", "notice"), 1)
        self.assertFalse(self.inputs())

    def test_lost_focus_before_input(self):
        def lost(tool, *args):
            if tool == "game-front-check" and (self.run_dir / "auto-notice-1.png").exists():
                raise subprocess.CalledProcessError(1, tool)
            self.fake(tool, *args)

        self.commands.side_effect = lost
        with self.assertRaises(subprocess.CalledProcessError):
            self.replay("P99b", "notice")
        self.assertFalse(self.inputs())

    def test_notice_and_manager_require_the_same_verified_menu_before_observing(self):
        (menu,) = self.env["ROUTES"]["manager"]
        self.assertIn(menu, self.env["PAST_NOTICE"])
        path = self.evidence / (menu.reference + ".png")
        path.unlink()
        for error in (FileNotFoundError, ValueError):
            for route in ("notice", "manager"):
                with self.subTest(route=route, error=error), self.assertRaises(error):
                    self.replay("P99b", route)
            self.commands.assert_not_called()
            path.write_bytes(b"not the pinned frame")

    def test_require_guard_and_fixed_references(self):
        for name in ("P21/auto-notice-1.png", "P17/R01h.png"):
            path = self.evidence / name
            path.write_bytes(b"other")
            with self.assertRaises(ValueError):
                self.replay("P99b", "notice")
            self.image.save(path)
        with patch.dict(self.env, HOST=self.host / "missing"), self.assertRaises(ValueError):
            self.replay("P99b", "front")
        self.lock.close()
        with self.assertRaises(ValueError):
            self.replay("P99b", "front")
        self.commands.assert_not_called()

    def test_cli(self):
        main = self.env["main"]
        with patch("sys.stderr"):
            for args in [[], ["../P99b", "notice"], ["P99b", "arbitrary"]]:
                self.assertEqual(main(["game-replay", *args]), 2)
        self.commands.assert_not_called()
        for route in ("continue", "briefing"):
            self.assertEqual(main(["game-replay", "P99b", route]), 0)
        self.image.paste("white", (954, 159, 1140, 366))
        self.assertEqual(main(["game-replay", "P99b", "campaign"]), 1)
        self.assertEqual(len(self.inputs()), 6)
        self.commands.side_effect = subprocess.TimeoutExpired("helper", 35)
        self.assertEqual(main(["game-replay", "P99b", "notice"]), 3)
        with patch("subprocess.run") as run:
            self.call("game-front-check")
            run.assert_called_once_with(
                [self.host / "game-front-check"], check=True, timeout=35, stdin=subprocess.DEVNULL
            )

    def test_refuse_redirect_or_late_missing_reference_before_first_action(self):
        for path in [self.host / "game.lock", self.host / ".game-run-active", self.evidence / "P10/L04b.png"]:
            moved = path.rename(path.with_suffix(".original"))
            path.symlink_to(moved)
            with self.assertRaises(ValueError):
                self.replay("P99b", "front")
            moved.replace(path)
        first, second, *_ = self.env["ROUTES"]["front"]
        (alt,) = self.env["ROUTES"]["may-end"]
        (self.evidence / (alt.alternate + ".png")).unlink()
        with self.assertRaises(FileNotFoundError):
            self.replay("P99b", "front", (first, second._replace(alternate=alt.alternate)))
        (self.evidence / "P19/R02d.png").unlink()
        with self.assertRaises(FileNotFoundError):
            self.replay("P99b", "campaign")
        self.commands.assert_not_called()


load_tests = registered(Replay)
