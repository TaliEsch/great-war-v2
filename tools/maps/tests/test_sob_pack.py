"""Binary CH SOB packing, empty-grid compaction, readback verification and batch CLI."""

import io
import json
import os
import stat
import struct
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

from tools.maps import editor
from tools.maps.mapformat import ch, identity, sob, sob_pack
from tools.maps.mapformat.sob_pack import (
    CHUNK_BOUNDS,
    CHUNK_HEADER,
    CHUNK_OBJECTS,
    CHUNK_REGION_GRID32,
    CHUNK_REGION_GRID64,
    MICRO_MAP_HEIGHT,
    MICRO_MAP_WIDTH,
    MICRO_MAX_BOUNDS,
    MICRO_MIN_BOUNDS,
    encode_tree,
    is_binary,
    pack_directory,
    pack_sob,
    parse_binary_sob,
    unpack_tree,
    verify_sob,
)
from tools.twwf.tests import registered

from .test_mapformat import job_scratch
from .test_probes import cli


def _sob_xml_doc(dims, bounds, body_xml, tail_xml, user_data="0, 0"):
    w, h, cell = dims
    bw, bh = bounds
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n<ChunkFile>\n'
        f"<Header><UserData>{user_data}</UserData></Header>\n"
        '<Chunk Name="0" Id="0">'
        f'<MicroChunk Name="GameModeClass::MAP_WIDTH_CHUNK" Id="13"><Float>{w * cell:.6f}</Float></MicroChunk>'
        f'<MicroChunk Name="GameModeClass::MAP_HEIGHT_CHUNK" Id="14"><Float>{h * cell:.6f}</Float></MicroChunk>'
        '</Chunk>\n<Chunk Name="2" Id="2">'
        '<MicroChunk Name="GameModeClass::MAP_MIN_BOUNDS_CHUNK" Id="145">'
        f"<Vector3>{-bw:.6f} {-bh:.6f} 0.000000</Vector3></MicroChunk>"
        '<MicroChunk Name="GameModeClass::MAP_MAX_BOUNDS_CHUNK" Id="146">'
        f"<Vector3>{bw:.6f} {bh:.6f} 0.000000</Vector3></MicroChunk></Chunk>\n"
        f"{body_xml}{tail_xml}</ChunkFile>\n"
    ).encode()


def synthetic_detail_sob(h: int, w: int, leaf: str, *, cell: float = 40.0, rim: int = 6) -> bytes:
    """Build a minimal valid XML ChunkFile SOB with one generic marker and empty 64-bit region grid."""
    pw, ph = (w - 2 * rim) * cell / 2.0, (h - 2 * rim) * cell / 2.0
    raw_hex = bytes(h * w * 8).hex()
    body = (
        '<Chunk Name="140" Id="140"><Chunk Name="125" Id="125"><Chunk Name="126" Id="126">'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK" Id="3">'
        "<String>MARKER_GENERIC_GREEN</String></MicroChunk>"
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK" Id="30"><Int32>5</Int32></MicroChunk>'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_FACTION_NAME_MICROCHUNK" Id="32">'
        "<String>ENVIRONMENTPLAYER</String></MicroChunk>"
        '</Chunk><Chunk Name="141" Id="141"><Chunk Name="142" Id="142"><String>PositionComponent</String></Chunk>'
        '<Chunk Name="-280295719" Id="-280295719"><MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0">'
        "<Vector3>0.000000 0.000000 0.000000</Vector3></MicroChunk></Chunk></Chunk></Chunk></Chunk>\n"
        '<Chunk Name="7000" Id="7000"><Chunk Name="TERRAIN_REGION_VARS_CHUNK" Id="1">'
        f'<MicroChunk Name="TERRAIN_REGION_WIDTH_MC" Id="0"><Float>{w:.6f}</Float></MicroChunk>'
        f'<MicroChunk Name="TERRAIN_REGION_HEIGHT_MC" Id="1"><Float>{h:.6f}</Float></MicroChunk>'
        f'<MicroChunk Name="TERRAIN_REGION_CELLSIZE_MC" Id="2"><Float>{cell:.6f}</Float></MicroChunk></Chunk>'
        '<Chunk Name="TERRAIN_REGION_INSTANCE_CHUNK" Id="2"><Chunk Name="TERRAIN_REGION_INSTANCE_NAME" Id="0">'
        "<String>Allied</String></Chunk>"
        '<MicroChunk Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC" Id="1"><Int32>0</Int32></MicroChunk></Chunk>'
        f'<Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK" Id="3"><Raw>{raw_hex}</Raw></Chunk></Chunk>\n'
    )
    tail = (
        '<Chunk Name="7008" Id="7008"><Chunk Name="0" Id="0"><Chunk Name="1" Id="1">'
        f'<MicroChunk Name="SOB_INSTANCE_DATA_NAME_MICROCHUNK" Id="100"><String>{leaf}_SHARED</String></MicroChunk>'
        "</Chunk></Chunk></Chunk>\n"
    )
    return _sob_xml_doc((w, h, cell), (pw, ph), body, tail)


def _synthetic_sob(*, with_regions=False, bit_index=20, with_custom_color=False, user_data="0, 0"):
    width, height, cell = 4, 3, 40.0
    cells = [0] * (width * height)
    if with_regions:
        cells[0] = cells[5] = 1 << bit_index
    raw_hex = b"".join(v.to_bytes(8, "little") for v in cells).hex().upper()
    region_inst = (
        '<Chunk Name="TERRAIN_REGION_INSTANCE_CHUNK" Id="8032015">'
        '<Chunk Name="TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK" Id="8032111">'
        f'<MicroChunk Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC" Id="0"><Int32>{bit_index}</Int32></MicroChunk>'
        '<MicroChunk Name="TERRAIN_REGION_INSTANCE_USER_FLOAT_MC" Id="5"><Float>0.000000</Float></MicroChunk>'
        '<MicroChunk Name="TERRAIN_REGION_INSTANCE_USER_INT_MC" Id="6"><Int32>0</Int32></MicroChunk></Chunk>'
        '<Chunk Name="TERRAIN_REGION_INSTANCE_NAME" Id="8032112"><String>Capturable_Region_Allied_Home</String></Chunk>'
        '<Chunk Name="TERRAIN_REGION_INSTANCE_DESC" Id="8032113"><String>Allied Home Region</String></Chunk></Chunk>'
        if with_regions
        else ""
    )
    color_mc = (
        '<MicroChunk Name="GameModeClass::MAP_CUSTOM_OBJECT_COLOR_MICROCHUNK" Id="38"><Int32>0</Int32></MicroChunk>'
        if with_custom_color
        else ""
    )
    body = (
        '<Chunk Name="143" Id="143"><MicroChunk Name="GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK" Id="33">'
        "<String>ENEMYPLAYER</String></MicroChunk></Chunk>\n"
        '<Chunk Name="140" Id="140"><Chunk Name="125" Id="125"><Chunk Name="126" Id="126">'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK" Id="3">'
        "<String>MARKER_PLAYER_START</String></MicroChunk>"
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK" Id="30"><Int32>3</Int32></MicroChunk>'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_FACTION_NAME_MICROCHUNK" Id="32">'
        "<String>HUMANPLAYER</String></MicroChunk></Chunk>"
        '<Chunk Name="141" Id="141"><Chunk Name="142" Id="142"><String>PositionComponent</String></Chunk>'
        '<Chunk Name="-280295719" Id="-280295719">'
        '<MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0"><Vector3>-40.000000 -20.000000 12.250000</Vector3>'
        "</MicroChunk>"
        '<MicroChunk Name="FACING_DATAPACK_CHUNK" Id="1"><Facing>0.000000 0.000000 45.010986</Facing></MicroChunk>'
        '<MicroChunk Name="HIDE_DATAPACK_CHUNK" Id="2"><Bool>false</Bool></MicroChunk>'
        '<MicroChunk Name="Z_OFFSET_DATAPACK_CHUNK" Id="3"><Float>0.000000</Float></MicroChunk></Chunk></Chunk>'
        '<Chunk Name="141" Id="141"><Chunk Name="142" Id="142"><String>NameComponent</String></Chunk>'
        '<Chunk Name="2053167279" Id="2053167279">'
        '<MicroChunk Name="NAME_DATAPACK_MICROCHUNK" Id="0"><String>MARKER_PLAYER_START_000</String></MicroChunk>'
        '<MicroChunk Name="GROUP_NAME_DATAPACK_MICROCHUNK" Id="1"><String /></MicroChunk>'
        '<MicroChunk Name="CAMPAIGN_TEAM_ID_MICROCHUNK" Id="7"><Int32>-1</Int32></MicroChunk></Chunk></Chunk></Chunk>'
        '<Chunk Name="125" Id="125"><Chunk Name="126" Id="126">'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_TYPE_NAME_MICROCHUNK" Id="3"><String>SPAWNER</String></MicroChunk>'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_EDITOR_ID_MICROCHUNK" Id="30"><Int32>10</Int32></MicroChunk>'
        '<MicroChunk Name="GameModeClass::MAP_OBJECT_FACTION_NAME_MICROCHUNK" Id="32">'
        "<String>ENEMYPLAYER</String></MicroChunk></Chunk>"
        '<Chunk Name="141" Id="141"><Chunk Name="142" Id="142"><String>SpawnerComponent</String></Chunk>'
        '<Chunk Name="-495378817" Id="-495378817"><Chunk Name="SPAWNER_OBJECT_LIST_CHUNK" Id="1">'
        '<Chunk Name="SPAWNER_OBJECT_CHUNK" Id="2"><Chunk Name="SPAWNER_OBJECT_VARIABLES_CHUNK" Id="3">'
        '<MicroChunk Name="SPAWNER_OBJECT_TYPE_NAME_MICROCHUNK" Id="11">'
        "<String>CAPTURE_POINT_ALLIED_01</String></MicroChunk>"
        '<MicroChunk Name="SPAWNER_OBJECT_EDITOR_ID_MICROCHUNK" Id="19"><Int32>11</Int32></MicroChunk></Chunk>'
        '<Chunk Name="SPAWNER_OBJECT_COMPONENT_CHUNK" Id="4">'
        '<Chunk Name="5" Id="5"><String>PositionComponent</String></Chunk><Chunk Name="-280295719" Id="-280295719">'
        '<MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0"><Vector3>20.000000 10.000000 0.000000</Vector3>'
        "</MicroChunk>"
        '<MicroChunk Name="FACING_DATAPACK_CHUNK" Id="1"><Facing>0.000000 0.000000 0.000000</Facing></MicroChunk>'
        "</Chunk></Chunk>"
        '<Chunk Name="SPAWNER_OBJECT_COMPONENT_CHUNK" Id="4">'
        '<Chunk Name="5" Id="5"><String>NameComponent</String></Chunk>'
        '<Chunk Name="2053167279" Id="2053167279"><MicroChunk Name="NAME_DATAPACK_MICROCHUNK" Id="0">'
        "<String>CAPTURE_POINT_ALLIED_01_000</String></MicroChunk></Chunk></Chunk></Chunk></Chunk></Chunk></Chunk>"
        '<Chunk Name="141" Id="141"><Chunk Name="142" Id="142"><String>PositionComponent</String></Chunk>'
        '<Chunk Name="-280295719" Id="-280295719"><MicroChunk Name="POSITION_DATAPACK_CHUNK" Id="0">'
        "<Vector3>40.000000 20.000000 0.000000</Vector3></MicroChunk>"
        '<MicroChunk Name="FACING_DATAPACK_CHUNK" Id="1"><Facing>0.000000 0.000000 0.000000</Facing></MicroChunk>'
        "</Chunk></Chunk></Chunk></Chunk>\n"
        '<Chunk Name="133" Id="133" />\n'
        '<Chunk Name="6000" Id="6000"><Chunk Name="TERRAIN_REGION_MAIN_CHUNK" Id="8032011">'
        '<Chunk Name="TERRAIN_REGION_VARS_CHUNK" Id="8032012">'
        f'<MicroChunk Name="TERRAIN_REGION_WIDTH_MC" Id="0"><Int32>{width}</Int32></MicroChunk>'
        f'<MicroChunk Name="TERRAIN_REGION_HEIGHT_MC" Id="1"><Int32>{height}</Int32></MicroChunk>'
        f'<MicroChunk Name="TERRAIN_REGION_CELLSIZE_MC" Id="2"><Float>{cell:.6f}</Float></MicroChunk></Chunk>'
        f'<Chunk Name="TERRAIN_REGION_BITS_DATA_64_CHUNK" Id="8032016"><Raw>{raw_hex}</Raw></Chunk>'
        f'<Chunk Name="TERRAIN_REGION_INSTANCES_CHUNK" Id="8032014">{region_inst}</Chunk></Chunk></Chunk>\n'
    )
    tail = (
        f'<Chunk Name="7007" Id="7007">{color_mc}</Chunk>\n'
        '<Chunk Name="7008" Id="7008"><Chunk Name="0" Id="0"><Chunk Name="11" Id="11">'
        '<Chunk Name="12" Id="12"><String /></Chunk><Chunk Name="13" Id="13"><String /></Chunk></Chunk>'
        '<Chunk Name="2" Id="2" /><Chunk Name="7" Id="7" /><Chunk Name="9" Id="9" /></Chunk></Chunk>\n'
    )
    return _sob_xml_doc((width, height, cell), (80.0, 60.0), body, tail, user_data=user_data)


class BinarySobPack(unittest.TestCase):
    def test_ctrl_compacts_empty_grid_and_verifies(self):
        raw = _synthetic_sob(with_regions=False)
        self.assertFalse(is_binary(raw))
        packed = pack_sob(raw)
        self.assertTrue(is_binary(packed))
        proof = verify_sob(raw, packed)
        self.assertTrue(proof["verified"])
        self.assertEqual(proof["grid_chunk_id"], CHUNK_REGION_GRID32)
        self.assertEqual(proof["grid_cells"], 12)
        self.assertEqual(proof["grid_nonzero"], 0)
        self.assertEqual(encode_tree(unpack_tree(packed)), packed)

        uncompacted = pack_sob(raw, compact_empty_grid=False)
        proof64 = verify_sob(raw, uncompacted)
        self.assertEqual(proof64["grid_chunk_id"], CHUNK_REGION_GRID64)
        self.assertLess(proof["plain_bytes"], proof64["plain_bytes"])

    def test_shared_preserves_64bit_regions_and_custom_color(self):
        for bit in (20, 63):
            raw = _synthetic_sob(with_regions=True, bit_index=bit, with_custom_color=True)
            packed = pack_sob(raw)
            proof = verify_sob(raw, packed)
            self.assertTrue(proof["verified"])
            self.assertEqual(proof["grid_chunk_id"], CHUNK_REGION_GRID64)
            self.assertEqual(proof["grid_nonzero"], 2)

    def test_parse_binary_sob_matches_xml_parser(self):
        for with_regions in (False, True):
            raw = _synthetic_sob(with_regions=with_regions, bit_index=28)
            # Also exercise empty optional <String /> name/faction parity with editor.parse_sob.
            raw = raw.replace(b"<String>MARKER_PLAYER_START_000</String>", b"<String />", 1)
            packed = pack_sob(raw)
            xml_doc = editor.parse_sob(Path("FIELD_CTRL.sob"), raw)[1]
            bin_doc = parse_binary_sob(Path("FIELD_CTRL.sob"), packed)
            for key in ("file", "size", "bounds", "region_grid", "regions", "counts"):
                self.assertEqual(bin_doc[key], xml_doc[key])
            self.assertEqual(len(bin_doc["objects"]), len(xml_doc["objects"]))
            for b_obj, x_obj in zip(bin_doc["objects"], xml_doc["objects"], strict=True):
                for field_name in ("id", "parent", "type", "faction", "name"):
                    self.assertEqual(b_obj[field_name], x_obj[field_name])
                for bv, xv in zip(b_obj["xyz"], x_obj["xyz"], strict=True):
                    self.assertEqual(struct.pack("<f", bv), struct.pack("<f", xv))

    def test_detects_tampering_and_invalid_inputs(self):
        raw = _synthetic_sob(with_regions=True)
        packed = pack_sob(raw)
        # Flip one byte in compressed payload -> CH CRC rejects.
        bad_crc = packed[:-1] + bytes([packed[-1] ^ 0xFF])
        with self.assertRaises(ValueError):
            verify_sob(raw, bad_crc)
        # Mutate a string value in XML -> verify_sob rejects.
        mutated_str = raw.replace(b"<String>HUMANPLAYER</String>", b"<String>ENEMYPLAYER</String>", 1)
        with self.assertRaises(ValueError):
            verify_sob(mutated_str, packed)
        # Flip one cell bit inside the XML <Raw> region grid -> verify_sob rejects.
        raw_start = raw.index(b"<Raw>") + len(b"<Raw>")
        flipped_hex = b"1" if raw[raw_start : raw_start + 1] == b"0" else b"0"
        mutated_grid = raw[:raw_start] + flipped_hex + raw[raw_start + 1 :]
        with self.assertRaises(ValueError):
            verify_sob(mutated_grid, packed)
        # Double-packing binary input must fail closed.
        with self.assertRaises(ValueError):
            pack_sob(packed)
        # Non-zero UserData must fail closed.
        with self.assertRaises(ValueError):
            pack_sob(_synthetic_sob(user_data="1, 0"))
        # Unknown tag or DTD must fail closed.
        with self.assertRaises(ValueError):
            pack_sob(raw.replace(b"<Bool>false</Bool>", b"<UInt64>0</UInt64>", 1))
        with self.assertRaises(ValueError):
            pack_sob(b"<!DOCTYPE x>" + raw)
        # Non-finite float must fail closed.
        with self.assertRaises(ValueError):
            pack_sob(raw.replace(b"12.250000", b"nan", 1))
        # Empty grid with declared bit >= 32 must stay 64-bit.
        raw_hi = _synthetic_sob(with_regions=True, bit_index=40).replace(
            (1 << 40).to_bytes(8, "little").hex().upper().encode("ascii"), b"0" * 16
        )
        proof_hi = verify_sob(raw_hi, pack_sob(raw_hi))
        self.assertEqual(proof_hi["grid_chunk_id"], CHUNK_REGION_GRID64)

    def test_parse_binary_sob_rejects_malformed_chunks(self):
        # Non-finite width (+inf) in binary header must raise ValueError.
        hdr_inf = struct.pack("<BBf", MICRO_MAP_WIDTH, 4, float("inf")) + struct.pack(
            "<BBf", MICRO_MAP_HEIGHT, 4, 120.0
        )
        bnds_ok = struct.pack("<BB3f", MICRO_MIN_BOUNDS, 12, -80.0, -60.0, 0.0) + struct.pack(
            "<BB3f", MICRO_MAX_BOUNDS, 12, 80.0, 60.0, 0.0
        )
        with self.assertRaises(ValueError):
            parse_binary_sob(Path("BAD.sob"), encode_tree([(CHUNK_HEADER, hdr_inf), (CHUNK_BOUNDS, bnds_ok)]))
        # Non-empty leaf bytes in CHUNK_OBJECTS must raise ValueError.
        hdr_ok = struct.pack("<BBf", MICRO_MAP_WIDTH, 4, 160.0) + struct.pack("<BBf", MICRO_MAP_HEIGHT, 4, 120.0)
        bad_objs = encode_tree([(CHUNK_HEADER, hdr_ok), (CHUNK_BOUNDS, bnds_ok), (CHUNK_OBJECTS, b"\x01")])
        with self.assertRaises(ValueError):
            parse_binary_sob(Path("BAD.sob"), bad_objs)
        # Truncated Float microchunk must raise ValueError, not struct.error.
        hdr_short = struct.pack("<BBH", MICRO_MAP_WIDTH, 2, 0) + struct.pack("<BBf", MICRO_MAP_HEIGHT, 4, 120.0)
        with self.assertRaises(ValueError):
            parse_binary_sob(Path("BAD.sob"), encode_tree([(CHUNK_HEADER, hdr_short), (CHUNK_BOUNDS, bnds_ok)]))

    def test_directory_batch_permissions_and_case_insensitivity(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "src"
            field = src / "field_a" / "game"
            field.mkdir(parents=True, mode=0o700)
            ctrl = _synthetic_sob(with_regions=False)
            shared = _synthetic_sob(with_regions=True)
            (field / "F_CTRL.SOB").write_bytes(ctrl)
            (field / "F_SHARED.sob").write_bytes(shared)
            (field / "F.TED").write_bytes(b"ted-bytes")
            dst = root / "dst"
            report = pack_directory(src, dst, copy_siblings=True)
            self.assertEqual(report["files"], 2)
            self.assertEqual(report["copied_siblings"], 1)
            self.assertTrue((dst / "sob_pack_report.json").is_file())
            self.assertEqual((dst / "field_a/game/F.TED").read_bytes(), b"ted-bytes")
            # Verify 0700 on dst and every intermediate directory, and 0600 on every written file.
            for folder in (dst, dst / "field_a", dst / "field_a/game"):
                self.assertEqual(stat.S_IMODE(folder.lstat().st_mode), 0o700)
            for out_file in (
                dst / "sob_pack_report.json",
                dst / "field_a/game/F_CTRL.SOB",
                dst / "field_a/game/F_SHARED.sob",
                dst / "field_a/game/F.TED",
            ):
                self.assertEqual(stat.S_IMODE(out_file.lstat().st_mode), 0o600)
            # Source files remain untouched plain text.
            self.assertEqual((field / "F_CTRL.SOB").read_bytes(), ctrl)
            # Refuses overwriting, nested destination, non-private pre-existing dst, or symlinked intermediate dir.
            with self.assertRaises(ValueError):
                pack_directory(src, src)
            with self.assertRaises(ValueError):
                pack_directory(src, src / "nested")
            with self.assertRaises(FileExistsError):
                pack_directory(src, dst)
            wide_dst = root / "wide_dst"
            wide_dst.mkdir(mode=0o755)
            os.chmod(wide_dst, 0o755)
            with self.assertRaises(ValueError):
                pack_directory(src, wide_dst)
            self.assertEqual(stat.S_IMODE(wide_dst.lstat().st_mode), 0o755)
            link_dst = root / "link_dst"
            link_dst.mkdir(mode=0o700)
            escape = root / "escape"
            escape.mkdir(mode=0o700)
            (link_dst / "field_a").symlink_to(escape)
            with self.assertRaises(ValueError):
                pack_directory(src, link_dst)

    def test_standalone_cli_main(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "src"
            src.mkdir(mode=0o700)
            ctrl = _synthetic_sob(with_regions=False)
            (src / "CLI_CTRL.sob").write_bytes(ctrl)
            (src / "CLI.ted").write_bytes(b"ted")
            dst = root / "out"
            buf = io.StringIO()
            with redirect_stdout(buf):
                sob_pack.main(["--src", str(src), "--dst", str(dst), "--copy-siblings", "--keep-grid64"])
            summary = json.loads(buf.getvalue())
            self.assertEqual(summary["files"], 1)
            self.assertEqual(summary["copied_siblings"], 1)
            packed = (dst / "CLI_CTRL.sob").read_bytes()
            proof = verify_sob(ctrl, packed)
            self.assertEqual(proof["grid_chunk_id"], CHUNK_REGION_GRID64)
            self.assertEqual((dst / "CLI.ted").read_bytes(), b"ted")

    def test_mapformat_cli_pack_sob(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            scratch = base / "scratch"
            scratch.mkdir(mode=0o700)
            src = base / "sample_CTRL.sob"
            raw = _synthetic_sob(with_regions=False)
            src.write_bytes(raw)
            with job_scratch(scratch):
                out_lines = cli("pack-sob", str(src))
            self.assertEqual(len(out_lines), 1)
            rec = out_lines[0]
            out_path = Path(rec["output"])
            self.assertTrue(out_path.is_file())
            packed = out_path.read_bytes()
            self.assertEqual(identity(packed)["sha256"], rec["after"]["sha256"])
            self.assertTrue(verify_sob(raw, packed)["verified"])
            ch.decode(packed, ch.SOB)

    def test_scenery_destructibles_append_then_pack(self):
        base = _synthetic_sob(with_regions=True, bit_index=24)
        obj = sob.Objects(Path("FIELD_SHARED.sob"), base)
        updated = obj.append_destructibles(
            [{"prop_type": "P_VILLAGE_HOUSE_01", "x": 12.5, "y": -8.25, "z": 3.5, "yaw_deg": 90.0}]
        )
        packed = pack_sob(updated)
        proof = verify_sob(updated, packed)
        self.assertTrue(proof["verified"])
        self.assertEqual(proof["grid_chunk_id"], CHUNK_REGION_GRID64)
        bin_doc = parse_binary_sob(Path("FIELD_SHARED.sob"), packed)
        self.assertEqual(bin_doc["counts"]["P_VILLAGE_HOUSE_01"], 1)

    def test_private_stock_xml_sobs(self):
        if "TWWF_SKIRMISH_SAMPLE" not in os.environ:
            self.skipTest("private sample not provisioned")
        root = Path(os.environ["TWWF_SKIRMISH_SAMPLE"]) / "SampleMods/SkirmishTestMap/Data/Art/Maps/ServerObjects"
        for name, expected_grid, max_bytes in (
            ("PUB_20x25_MAP_01_00_ALLIED_CTRL.sob", CHUNK_REGION_GRID32, 6000),
            ("PUB_20x25_MAP_01_00_SHARED.sob", CHUNK_REGION_GRID64, 60000),
        ):
            path = root / name
            raw = path.read_bytes()
            packed = pack_sob(raw)
            self.assertLess(len(packed), max_bytes)
            proof = verify_sob(raw, packed)
            self.assertTrue(proof["verified"])
            self.assertEqual(proof["grid_chunk_id"], expected_grid)
            xml_doc = editor.parse_sob(path, raw)[1]
            bin_doc = parse_binary_sob(path, packed)
            self.assertEqual(bin_doc["size"], xml_doc["size"])
            self.assertEqual(bin_doc["bounds"], xml_doc["bounds"])
            self.assertEqual(bin_doc["region_grid"], xml_doc["region_grid"])
            self.assertEqual(bin_doc["regions"], xml_doc["regions"])
            self.assertEqual(bin_doc["counts"], xml_doc["counts"])
            self.assertEqual(len(bin_doc["objects"]), len(xml_doc["objects"]))


load_tests = registered(BinarySobPack)
