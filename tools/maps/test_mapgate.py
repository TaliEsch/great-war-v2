"""Original graphs and generated minimal XML; no shipped content required."""

import contextlib
import io
import json
import random
import struct
import tempfile
import unittest
from pathlib import Path

from editor import editor, template, woods
from mapgate import load, main
from topology import SIDES, analyse, projection

from tools.twwf.tests import registered

EDGE_PROBABILITY = 0.45


FORK = Path(__file__).with_name("fixtures") / "fork.json"


def cli(*args):
    with contextlib.redirect_stdout(io.StringIO()) as f:
        code = main(list(map(str, args)))
    return code, json.loads(f.getvalue())


def allied(data):
    return analyse(data)["objectives"]["B"]["allied"]


class Corridors(unittest.TestCase):
    def setUp(self):
        self.data = load(FORK)
        self.nodes = self.data["nodes"]
        self.edges = self.data["edges"]

    def test_symmetry_and_known_layers(self):
        report = analyse(self.data)
        self.assertEqual(report["movement_symmetry"], 1)
        self.assertEqual(report["gate"]["status"], "screened")
        self.assertEqual(report["gate"]["balance"], "unverified")
        for seat in report["objectives"]["B"].values():
            self.assertEqual(seat["choice"], "viable_bypass")
            self.assertEqual((seat["cost"], seat["drawn_length"]), (10, 10))
            self.assertEqual((seat["ascent"], seat["descent"], seat["mean_height"]), (2, 1, 1.25))
            self.assertEqual((seat["cover"], seat["own_visible"], seat["enemy_visible"]), (0.25, 1, 0.75))
            self.assertEqual((seat["own_artillery"], seat["enemy_artillery"]), (0.5, 0.75))
            self.assertEqual(seat["bypass"]["cover"], 0.5)
            self.assertEqual(seat["bypass"]["enemy_visible"], 0.25)
        self.assertEqual(report["objective_points"]["B"]["artillery"]["central"], True)
        self.edges.reverse()
        self.assertEqual(report, analyse(self.data))

    def test_equal_cost_can_hide_a_dominant_profile(self):
        self.assertEqual(allied(self.data)["profile_preference"], "tradeoff")
        self.nodes[3]["visible"]["allied"] = True
        r = analyse(self.data)
        self.assertEqual(r["objectives"]["B"]["allied"]["profile_preference"], "bypass")
        self.assertEqual(r["movement_symmetry"], 1)
        self.assertEqual(r["gate"]["warnings"], ["profile_dominance:allied:B"])
        del self.nodes[3]["cover"]
        self.assertIsNone(allied(self.data)["profile_preference"])

    def test_swap_preserves_cost_ratio_and_reverses_deltas(self):
        self.edges[0]["cost"] = 2
        before = analyse(self.data)
        self.assertEqual(before["movement_symmetry"], 0.7)
        self.assertIn("cost_gap:B:B", before["gate"]["warnings"])
        self.assertIn("choice_gap:B:B", before["gate"]["warnings"])
        for n in self.nodes:
            if "spawn" in n:
                n["spawn"] = SIDES[1 - SIDES.index(n["spawn"])]
            for key in ("visible", "artillery"):
                a, b = SIDES
                n[key][a], n[key][b] = n[key][b], n[key][a]
        after = analyse(self.data)
        self.assertEqual(after["movement_symmetry"], before["movement_symmetry"])
        self.assertEqual(after["comparisons"][0]["cost_delta"], 3)
        self.assertEqual(before["objectives"]["B"]["central"], after["objectives"]["B"]["allied"])
        self.assertEqual(before["objectives"]["B"]["allied"], after["objectives"]["B"]["central"])

    def test_paired_objectives(self):
        self.nodes[2]["objective"] = "A"
        self.nodes[4]["objective"] = "X"
        self.assertAlmostEqual(analyse(self.data)["movement_symmetry"], 5 / 9)
        self.data["pairs"] = [["A", "X"]]
        self.assertEqual(analyse(self.data)["movement_symmetry"], 1)
        self.data["pairs"].append(["X", "B"])
        with self.assertRaises(ValueError):
            analyse(self.data)

    def test_cheap_then_costly_then_forced(self):
        self.edges[2]["cost"] = 8.5
        self.assertEqual(allied(self.data)["choice"], "viable_bypass")
        self.edges[2]["cost"] = 9
        r = allied(self.data)
        self.assertEqual(r["choice"], "dominant")
        self.assertEqual(r["chokes"], [])
        self.assertEqual(len(r["detours"]), 3)
        self.assertEqual(r["detours"][0], {"node": "a1", "replacement_cost": 14})
        self.edges.pop(2)
        r = allied(self.data)
        self.assertEqual(r["choice"], "forced")
        self.assertIsNone(r["bypass"])
        self.assertEqual(analyse(self.data)["choke_node_uses"], {"a1": 1})
        self.assertEqual(r["chokes"][1], {"edge": ["west", "a1"]})

    def test_one_hop_no_reuse(self):
        self.edges[:] = [{"a": "west", "b": "mid"}, {"a": "east", "b": "mid"}]
        self.assertEqual(allied(self.data)["chokes"], [{"edge": ["west", "mid"]}])
        self.edges.extend([{"a": "west", "b": "a2"}, {"a": "a2", "b": "mid"}])
        self.assertEqual(allied(self.data)["bypass"]["cost"], 10)
        self.nodes[-1]["spawn"] = "allied"
        self.assertEqual(allied(self.data)["choice"], "already_at_goal")
        self.assertEqual(analyse(self.data)["movement_symmetry"], 0)

    def test_no_disjoint_does_not_imply_a_cut(self):
        self.edges[:] = [
            dict(a=a, b=b, cost=c)
            for a, b, c in [
                ("west", "a1", 2),
                ("a1", "a2", 1),
                ("a2", "mid", 2),
                ("west", "a2", 4),
                ("a1", "mid", 4),
                ("east", "mid", 5),
            ]
        ]
        r = allied(self.data)
        self.assertIsNone(r["bypass"])
        self.assertEqual(r["choice"], "no_cheap_disjoint_bypass")
        self.assertEqual(r["chokes"] + r["detours"], [])

    def test_unreachable_and_isolated(self):
        self.edges[:] = [e for e in self.edges if e["b"] != "mid"]
        report = analyse(self.data)
        self.assertEqual(report["gate"]["status"], "blocked")
        self.assertEqual(report["isolated"], ["mid"])
        self.assertEqual(report["inaccessible"], ["mid"])
        self.assertIsNone(report["movement_symmetry"])
        self.assertFalse(report["objectives"]["B"]["central"]["reachable"])
        self.assertEqual(projection(report)["objectives"], [dict(id="B", allied_cost=None, central_cost=None)])
        self.data["scope"] = "partial"
        self.assertIsNone(allied(self.data)["reachable"])
        with self.assertRaises(ValueError):
            projection(analyse(self.data))
        self.edges.clear()
        self.assertIn("movement_edges", analyse(self.data)["gate"]["missing"])
        self.data["scope"] = "synthetic"
        self.assertEqual(analyse(self.data)["gate"]["status"], "blocked")

    def test_mixed_exits(self):
        self.nodes[2]["spawn"] = "allied"
        self.nodes[3]["spawn"] = "allied"
        del self.edges[2:4]
        report = analyse(self.data)
        r = report["objectives"]["B"]["allied"]
        self.assertEqual(r["spawn_costs"], dict(west=10, a1=5, a2=None))
        self.assertEqual(r["cost"], 5)
        self.assertIn("disconnected_exit:allied:B", report["gate"]["warnings"])

    def test_absent_layers_are_not_zero(self):
        del self.nodes[2]["height"], self.nodes[2]["cover"], self.nodes[2]["visible"]["central"]
        del self.data["provenance"]["artillery"]
        report = analyse(self.data)
        self.assertEqual(report["gate"]["status"], "incomplete")
        self.assertIn("source:artillery", report["gate"]["missing"])
        self.assertEqual(report["layer_holes"]["visible:central"], ["a1"])
        for key in ("ascent", "descent", "mean_height", "cover", "enemy_visible"):
            self.assertIsNone(report["objectives"]["B"]["allied"][key])
        self.assertEqual(report["objectives"]["B"]["central"]["cover"], 0.25)

    def test_v1_without_extensions(self):
        for k in ("provenance", "scope", "sources"):
            del self.data[k]
        for n in self.nodes:
            del n["visible"], n["artillery"], n["height"], n["cover"]
        self.data["units"] = "game"
        report = analyse(self.data)
        self.assertEqual(report["gate"]["status"], "incomplete")
        self.assertEqual(projection(report)["objectives"][0]["allied_cost"], 10)
        del self.nodes[1]["spawn"]
        report = analyse(self.data)
        self.assertIn("spawn:central", report["gate"]["missing"])
        self.assertIsNone(report["objectives"]["B"]["central"]["reachable"])
        with self.assertRaises(ValueError):
            projection(report)

    def test_mask_difference(self):
        self.nodes[-1]["artillery"]["central"] = False
        self.nodes[2]["visible"]["central"] = False
        report = analyse(self.data)
        self.assertEqual(report["gate"]["status"], "review")
        self.assertIn("objective_artillery_gap:B:B", report["gate"]["warnings"])
        self.assertIn("enemy_visible_gap:B:B", report["gate"]["warnings"])

    def test_scale(self):
        with self.assertRaises(ValueError):
            analyse(self.data, expected="game")
        self.data["units"] = "pixels"
        report = analyse(self.data)
        self.assertIn("supported_scale", report["gate"]["missing"])
        with self.assertRaises(ValueError):
            projection(report)

    def test_invalid(self):
        for change in [
            dict(version=True),
            dict(nodes=[]),
            dict(edges=[dict(a="west", b="?")]),
            dict(nodes=self.nodes * 2),
            dict(edges=self.edges * 2),
            dict(scope="estimated"),
            dict(edges=[dict(a="west", b="west")]),
            dict(provenance=None),
            dict(edges=[dict(a="west", b="east", cost=0)]),
        ]:
            with self.subTest(field=list(change)), self.assertRaises(ValueError):
                analyse(dict(self.data, **change))
        for change in [
            dict(x=float("nan")),
            dict(height=float("inf")),
            dict(cover=-0.2),
            dict(visible={"allied": 1}),
            dict(objective="B"),
            dict(spawn="west"),
        ]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                analyse(dict(self.data, nodes=[dict(self.nodes[0], **change), *self.nodes[1:]]))

    def test_against_exhaustive_simple_paths(self):
        # Independent oracle: enumerate all simple routes in 100 seeded seven-node graphs.
        rng = random.Random(1918)
        ids = [n["id"] for n in self.nodes]
        for _ in range(100):
            self.edges[:] = [
                dict(a=a, b=b, cost=rng.randint(1, 7))
                for i, a in enumerate(ids)
                for b in ids[:i]
                if rng.random() < EDGE_PROBABILITY
            ]
            if not self.edges:
                continue

            def paths(p, c):
                if p[-1] == "mid":
                    yield p, c
                    return
                for edge in self.edges:
                    ends = {edge["a"], edge["b"]}
                    if p[-1] in ends and len(ends - set(p)) == 1:
                        yield from paths(p + list(ends - set(p)), c + edge["cost"])

            all_paths = list(paths(["west"], 0))
            r = allied(self.data)
            self.assertEqual(r["cost"], min((c for _, c in all_paths), default=None))
            if not all_paths:
                continue
            p = r["path"]
            others = [(q, c) for q, c in all_paths if q != p and not set(p[1:-1]).intersection(q)]
            self.assertEqual((r["bypass"] or {}).get("cost"), min((c for _, c in others), default=None))
            for i in p[1:-1]:
                best = min((c for q, c in all_paths if i not in q), default=None)
                self.assertEqual({"node": i} in r["chokes"], best is None)
                self.assertEqual(
                    {"node": i, "replacement_cost": best} in r["detours"], best is not None and best > 1.35 * r["cost"]
                )


class Imports(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_cli(self):
        path = self.root / "projection.json"
        code, _ = cli("graph", FORK, "--w1", path)
        self.assertEqual(code, 0)
        self.assertEqual(
            load(path), dict(version=1, units="synthetic", objectives=[dict(id="B", allied_cost=10, central_cost=10)])
        )
        self.assertEqual(cli("graph", FORK, "--w1", path)[0], 2)
        path.write_text('{"version":1,"version":2}')
        self.assertIn("duplicate", cli("graph", path)[1]["gate"]["error"])
        self.assertEqual(cli("graph", FORK, "--expect-units", "game")[0], 2)

    def test_woods_inventory(self):
        f = self.root / "Data/MAPS.MEG"
        f.parent.mkdir()
        name = b"FAR_20X22_MAP_04_DUMMY.TED"
        f.write_bytes(b"\xff" * 16 + struct.pack("<IIH", 1, len(name) + 2, len(name)) + name)
        self.assertEqual(woods(self.root)["maps_names"], [name.decode()])
        f.write_bytes(f.read_bytes()[:-1])
        with self.assertRaises(ValueError):
            woods(self.root)
        f = self.root / "list.lua"
        f.write_text('{["ObjectType"]="dot", ["Position"]={["Y"]=9,["X"]=-2,}}')
        self.assertEqual(template(f)["extent"], [[-2, -2], [9, 9]])
        f.write_text("invalid")
        with self.assertRaises(ValueError):
            template(f)

    def test_sob_binding(self):
        path = self.root / "test.sob"
        path.write_text(minimal_sob())
        code, report = cli("sob", path)
        self.assertEqual(code, 3)
        self.assertIn("movement", report["gate"]["missing"])
        parent, child = report["editor"][0]["objects"][:2]
        self.assertEqual(parent["id"], child["parent"])
        self.assertNotEqual(parent["xyz"], child["xyz"])
        d = dict(load(FORK), units="game", scope="surveyed", files=report["files"])
        for i, key, dx in [(0, 3, 1), (1, 4, -1), (-1, 2, 0)]:
            n = d["nodes"][i]
            del n["x"], n["y"]
            n.update(anchor=f"test.sob#{key}", offset=[dx, 0])
        bound = editor([path], d)
        self.assertEqual(bound["bindings"]["west"]["x"], -6)
        self.assertEqual(bound["objectives"]["B"]["allied"]["cost"], 10)
        self.assertEqual(bound["gate"]["status"], "screened")
        n = d["nodes"][0]
        del n["offset"]
        self.assertIn("verified_exit:west", editor([path], d)["gate"]["missing"])
        n["offset"] = [50, 0]
        with self.assertRaises(ValueError):
            editor([path], d)
        d["nodes"][0] = load(FORK)["nodes"][0]
        self.assertIn("unbound:test.sob#3", editor([path], d)["gate"]["missing"])
        for change in [dict(files={}), dict(units="pixels"), dict(inactive={"test.sob#4": "off"})]:
            with self.assertRaises(ValueError):
                editor([path], dict(d, **change))
        path.write_text(minimal_sob().replace(">4</Float>", ">5</Float>"))
        self.assertEqual(cli("sob", path)[0], 2)
        path.write_text("<!DOCTYPE x><x/>")
        self.assertEqual(cli("sob", path)[0], 2)


def minimal_sob():
    def chunk(name, body):
        return f'<Chunk Name="{name}">{body}</Chunk>'

    def field(name, value, tag="Float"):
        return f'<MicroChunk Name="{name}"><{tag}>{value}</{tag}></MicroChunk>'

    def obj(idx, kind, x, nested="", child=False):
        prefix, meta, position, container = (
            (
                "SPAWNER_OBJECT_",
                "SPAWNER_OBJECT_VARIABLES_CHUNK",
                "SPAWNER_OBJECT_COMPONENT_CHUNK",
                "SPAWNER_OBJECT_CHUNK",
            )
            if child
            else ("GameModeClass::MAP_OBJECT_", "126", "141", "125")
        )
        info = field(prefix + "EDITOR_ID_MICROCHUNK", idx, "Int32") + field(
            prefix + "TYPE_NAME_MICROCHUNK", kind, "String"
        )
        xyz = field("POSITION_DATAPACK_CHUNK", f"{x} 0 37", "Vector3")
        return chunk(container, chunk(meta, info) + chunk(position, chunk("p", xyz)) + nested)

    header = "".join(
        field("GameModeClass::MAP_" + k + "_CHUNK", v, tag)
        for k, v, tag in [
            ("WIDTH", 20, "Float"),
            ("HEIGHT", 20, "Float"),
            ("MIN_BOUNDS", "-10 -10 0", "Vector3"),
            ("MAX_BOUNDS", "10 10 0", "Vector3"),
        ]
    )
    grid = "".join(field("TERRAIN_REGION_" + k + "_MC", v) for k, v in [("WIDTH", 5), ("HEIGHT", 5), ("CELLSIZE", 4)])
    magnet = "REINFORCEMENT_SPAWN_POINT_MAGNET_OBJECT"
    objects = obj(1, "SPAWNER", 1, obj(2, "CAPTURE_POINT_TEST", 0, child=True))
    objects += obj(3, magnet, -7) + obj(4, magnet, 7)
    return "<ChunkFile>" + chunk("h", header) + chunk("TERRAIN_REGION_VARS_CHUNK", grid) + objects + "</ChunkFile>"


load_tests = registered(Corridors, Imports)
