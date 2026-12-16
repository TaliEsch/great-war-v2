"""Original miniatures, not editor outputs. Check production signatures separately."""

import os
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

from tools.twwf.tests import registered

from . import check as c

CP, ALLY = c.SEATS
# Workers share only the work root; keep descendant and explicit paths subject to no-follow checks.
if "TWWF_SKIRMISH_SAMPLE" in os.environ:
    GAME = Path(os.environ["TWWF_SKIRMISH_SAMPLE"])
else:
    GAME = (Path(__file__).resolve().parents[2] / "work").resolve() / "game"
INSTANCES = GAME / "ModTools/src/xml/Instances.xml"
OBJECTS = GAME / "SampleMods/HistoricVimyRidge/Data/Art/Maps/ServerObjects"


def start_object(side):
    return OBJECTS / f"FAR_HSTY_MOD_VIMY_RIDGE01_StartObjects_{side}_001.sob"


def private_sample(*files):
    # An explicit root is mandatory in the local gate; don't skip a broken installation.
    return unittest.skipUnless(
        "TWWF_SKIRMISH_SAMPLE" in os.environ or all(path.is_file() for path in files),
        "private historical sample not installed",
    )


def put(parent, key, value):
    entry = ET.SubElement(parent, "MicroChunk", Name=key)
    ET.SubElement(entry, "TestScalar").text = str(value)


def fixture(cp):
    # Deliberately incomplete: impossible to mistake for a usable map.
    x, number, which = (8660, "000", 2) if cp else (-8620, "001", 1)
    filename = CP if cp else ALLY
    root = ET.Element("ChunkFile")
    for _ in range(9):
        ET.SubElement(root, "Test")
    for key, value in [
        ("WIDTH", 27320),
        ("HEIGHT", 33520),
        ("MIN_BOUNDS", "-12440 -15540 0"),
        ("MAX_BOUNDS", "12440 15540 0"),
    ]:
        put(root[1], c.GAME + key + "_CHUNK", value)
    for key, value in [
        ("SOB_NAME", filename),
        ("TED_NAME", "V2_BELLICOURT_00.ted"),
        ("NAME", filename[:-4]),
        ("DESC", ""),
        ("STARTING_GOLD", 0),
        ("VTOL_SEA_LEVEL", 0),
    ]:
        put(root[2], c.META + key + "_MICROCHUNK", value)
    put(root[6], "TERRAIN_REGION_WIDTH_MC", 683)
    put(root[6], "TERRAIN_REGION_HEIGHT_MC", 838)
    ET.SubElement(root[6], "Raw").text = "0" * (16 * 683 * 838)

    def obj(parent, kind, name, idx, pose):
        delta, facing = pose
        child = parent is not root[4]
        node = ET.SubElement(parent, "Chunk", Name="SPAWNER_OBJECT_CHUNK" if child else "125")
        meta = ET.SubElement(node, "Chunk", Name="SPAWNER_OBJECT_VARIABLES_CHUNK" if child else "126")
        prefix = "SPAWNER_OBJECT_" if child else c.GAME + "OBJECT_"
        if not child:
            put(meta, prefix + "FACTION_NAME_MICROCHUNK", "HUMANPLAYER")
        put(meta, prefix + "TYPE_NAME_MICROCHUNK", kind)
        put(meta, prefix + c.EDITOR, idx)
        group = ET.SubElement(node, "Chunk", Name="SPAWNER_OBJECT_COMPONENT_CHUNK" if child else "141")
        data = ET.SubElement(group, "Chunk")
        put(data, c.NAME, name)
        put(data, "EDITOR_ID_DATAPACK_MICROCHUNK", idx)
        put(data, c.POSITION, f"{x + delta} {-380 + delta} 250")
        put(data, c.OFFSET, 0)
        put(data, "FACING_DATAPACK_CHUNK", "0 0 " + str(facing))
        return node

    obj(root[4], "MARKER_PLAYER_START", "MARKER_PLAYER_START_" + number, 20, (0, 45.010986))
    flag = obj(root[4], "SPAWNER", "SPAWNER_000", 42, (75, 0))
    obj(
        flag,
        f"STRUCTURE_FACTION{which}_HQ_00_SPAWN_OBJECT",
        "GERMAN_COMMAND_TRNCH" if cp else "PLAYER_COMMAND_TRENCH",
        41,
        (0, 90.022003),
    )
    return root


class Starts(unittest.TestCase):
    def test_roles(self):
        left, right = fixture(False), fixture(True)

        def verify(root, name=CP):
            c.start(root, name, 250, ((0,), (0,)))

        with patch.object(c, "SIGNATURES", c.signatures(left)):
            verify(left, ALLY)
            verify(right)
            with self.assertRaises(ValueError):
                verify(left)
            for key, bad in [
                (c.NAME, "GERMAN_COMMAND_TRENCH"),
                (c.POSITION, "-8620 -380 250"),
                (c.POSITION, "8660 -380 nan"),
                (c.POSITION, "8660 -380 400"),
                ("FACING_DATAPACK_CHUNK", "0 0 45.010986"),
                ("SPAWNER_OBJECT_TYPE_NAME_MICROCHUNK", "STRUCTURE_FACTION1_HQ_00_SPAWN_OBJECT"),
                (c.GAME + "OBJECT_FACTION_NAME_MICROCHUNK", "ENEMYPLAYER"),
                (c.META + "DESC_MICROCHUNK", "OLD"),
                (c.META + "TED_NAME_MICROCHUNK", "OLD.ted"),
                (c.META + "STARTING_GOLD_MICROCHUNK", "9000"),
                ("SPAWNER_OBJECT_" + c.EDITOR, "20"),
                (c.GAME + "WIDTH_CHUNK", "29800"),
            ]:
                leaf = right.findall(f'.//MicroChunk[@Name="{key}"]/*')[-1]
                old, leaf.text = leaf.text, bad
                with self.subTest(key=key, bad=bad), self.assertRaises(ValueError):
                    verify(right)
                leaf.text = old
            flag = right[4][1]
            flag.append(flag[-1])
            with self.assertRaises(ValueError):
                verify(right)
            del flag[-1]
            del right[4][1]
            with self.assertRaises(ValueError):
                verify(right)
        with self.assertRaises(ValueError):  # production gate rejects even the well-placed toy
            verify(left, ALLY)

    def test_ctrl_ground(self):
        ctrl = ET.Element("Test")
        for cp, idx in [(True, 3), (False, 5)]:
            obj = fixture(cp)[4][0]
            obj.find(f'.//MicroChunk[@Name="{c.GAME}OBJECT_{c.EDITOR}"]/*').text = str(idx)
            obj.find(f'.//MicroChunk[@Name="{c.OFFSET}"]/*').text = "0.010000"
            ctrl.append(obj)
        self.assertEqual(c.ground(ET.tostring(ctrl)), {3: 249.99, 5: 249.99})
        del ctrl[1]
        with self.assertRaises(ValueError):
            c.ground(ET.tostring(ctrl))

    @private_sample(INSTANCES)
    def test_historical_states(self):
        xml = c.read(INSTANCES)
        self.assertEqual(c.stage.digest(xml), "78a3b6f3da2a713d2c16c84a1c3b047e3f4f25a1b753c6c67f4250b3bd73aa57")
        root = ET.fromstring(xml)
        proposal = c.settings(c.read(c.HERE / "states.xml"))
        for name in ["1916_Battle_Somme", "1918_Battle_Cantigny"]:
            historical = root.find(f'Instance[@Name="FAR_HSTY_{name}"]')
            self.assertEqual(historical.get("Variant"), c.stage.BASE)
            states = historical.find(proposal.tag)
            for entry in proposal:
                faction = entry.findtext("key")
                active = states.findall(f'entry[key="{faction}"]/value/entry')
                required = {v.text for v in entry.find("value")}
                if "1918" in name:
                    required.discard("British")  # French seat in this one
                self.assertTrue(required <= {v.text.strip() for v in active})

    def test_joins(self):
        base = c.expected(False)
        joined = c.expected(True)
        self.assertEqual([e.text for e in base.iter("StartingObjectsSOB")], [CP, ALLY])
        self.assertEqual(c.normalized(c.parse(ET.tostring(joined))), c.normalized(joined))
        self.assertNotEqual(c.normalized(base), c.normalized(joined))
        base.find(".//StartingObjectsSOB").text = ALLY
        self.assertNotEqual(c.normalized(base), c.normalized(c.expected(False)))
        states = ET.tostring(joined[0][-1])
        for bad in [
            states.replace(b"British", b"German"),
            states.replace(b"_1", b"_2"),
            states.replace(b"</value>", b"<entry>Free</entry></value>"),
        ]:
            with self.assertRaises(ValueError):
                c.settings(bad)
        with self.assertRaises(ValueError):
            c.parse(b"<!DOCTYPE x><x/>")

    def test_quarantine(self):
        scratch = self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(patch.object(c, "PRIVATE", Path(scratch).resolve()))
        c.private_root()
        with tempfile.TemporaryDirectory(dir=c.PRIVATE) as temp:
            root = Path(temp)
            folder = root / "a"
            folder.mkdir()
            for name in [CP, ALLY, c.stage.FIELD]:
                with (folder / name).open("xb") as out:
                    out.write(b"test")
            self.assertEqual(c.candidate(folder)[CP], b"test")
            with self.assertRaises(ValueError):
                c.candidate(str(root) + "/./a")
            (folder / "stale").touch(exist_ok=False)
            with self.assertRaises(ValueError):
                c.candidate(folder)
            (folder / "stale").unlink()
            (folder / ALLY).unlink()
            with self.assertRaises(ValueError):
                c.candidate(folder)
            for mode, links in [(0o100600, 2), (0o120777, 1)]:
                info = os.stat_result((mode, 0, 0, links, os.getuid(), 0, 4, 0, 0, 0))
                with patch.object(c.os, "stat", return_value=info), self.assertRaises(ValueError):
                    c.read_at(None, "mock-link")
            with self.assertRaises(ValueError):
                c.stage.snapshot(folder)

    @private_sample(*(start_object(side) for side in ("CP", "ALLY")))
    def test_editor_signatures(self):
        # Private, read-only evidence; never materialize a reduced list.
        for side, sha in [
            ("CP", "053573bb6baa4076a9b5ac72e61f4f932ca00c52e1e7491cfee787b001fad80e"),
            ("ALLY", "c23946599dd0fa63ddaa50f41d2ed069a4f794b4ba26fbdc29174a82e361cb08"),
        ]:
            data = c.read(start_object(side))
            self.assertEqual(c.stage.digest(data), sha)
            root = c.parse(data)
            self.assertEqual(c.signatures(root), c.SIGNATURES)
            self.assertEqual(c.record(root[4][0])[1], "MARKER_PLAYER_START")
            flag = root[4][1]
            self.assertEqual(c.record(flag)[1], "SPAWNER")
            target = flag.find('.//Chunk[@Name="SPAWNER_OBJECT_CHUNK"]')
            self.assertEqual(c.record(target, True)[2], c.SEATS[CP if side == "CP" else ALLY][2])
            with self.assertRaises(ValueError):
                c.start(root, CP, 250, ((0,), (0,)))


load_tests = registered(Starts)
