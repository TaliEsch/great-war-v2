#!/usr/bin/env python3
"""Pure-Python offline unit tests for tools/engine/dxbc.py and shader-pipeline hygiene.

Runs under tools/check tools and GitHub Actions CI with zero Wine invocations and zero game files.
"""

from __future__ import annotations

import math
import re
import struct
import tempfile
import unittest
from collections.abc import Callable
from pathlib import Path

from tools.engine import dxbc

REPO_ROOT = Path(__file__).resolve().parents[2]


def _make_rdef_chunk(shader_type: int, major: int, minor: int, bindings: list[tuple[str, int, int, int]]) -> bytes:
    hdr_size = 28
    rb_off = hdr_size
    rb_size = len(bindings) * 32
    creator_off = rb_off + rb_size
    strings = bytearray(b"test-compiler\x00")
    rb_bytes = bytearray()
    for name, rtype, bind_pt, bind_cnt in bindings:
        name_off = creator_off + len(strings)
        strings += name.encode("ascii") + b"\x00"
        rb_bytes += struct.pack("<8I", name_off, rtype, 5, 4, 0, bind_pt, bind_cnt, 0)
    ver_word = (shader_type << 16) | (major << 8) | minor
    hdr = struct.pack("<7I", 0, 0, len(bindings), rb_off, ver_word, 0, creator_off)
    return hdr + bytes(rb_bytes) + bytes(strings)


def _make_sgn_chunk(entries: list[tuple[str, int, int, int]]) -> bytes:
    strings = bytearray()
    str_base = 8 + len(entries) * 24
    rows = bytearray()
    for sem, sem_idx, reg, mask in entries:
        name_off = str_base + len(strings)
        strings += sem.encode("ascii") + b"\x00"
        rows += struct.pack("<5IBBH", name_off, sem_idx, 0, 3, reg, mask, mask, 0)
    return struct.pack("<2I", len(entries), 8) + bytes(rows) + bytes(strings)


def _make_shex_chunk(shader_type: int, major: int, minor: int, body_dwords: int = 4) -> bytes:
    ver_token = (shader_type << 16) | (major << 4) | minor
    total_dwords = 2 + body_dwords
    return struct.pack("<2I", ver_token, total_dwords) + (b"\x00\x00\x00\x00" * body_dwords)


def _make_synthetic_pgso12(isgn_dxbc: bytes, vs_dxbc: bytes, ps_dxbc: bytes) -> bytes:
    header = struct.pack("<5I", 3, 1, 0, 0, 0) + b"\x00\x00\x00\x00"
    meta = b"meta_shader\x00pass_0\x00"
    stage0 = struct.pack("<Q", len(isgn_dxbc)) + isgn_dxbc + b"\x00"
    stage1 = struct.pack("<I", len(vs_dxbc)) + vs_dxbc + b"\x00"
    stage2 = struct.pack("<I", len(ps_dxbc)) + ps_dxbc + b"\x00"
    return header + meta + stage0 + stage1 + stage2


class DxbcTests(unittest.TestCase):
    def test_build_and_parse_ps50_round_trip(self) -> None:
        rdef = _make_rdef_chunk(0xFFFF, 5, 0, [("g_hdr", 2, 0, 1), ("g_clamp", 3, 4, 1)])
        isgn = _make_sgn_chunk([("SV_Position", 0, 0, 0xF), ("TEXCOORD", 0, 1, 0x3)])
        osgn = _make_sgn_chunk([("SV_Target", 0, 0, 0xF)])
        shex = _make_shex_chunk(0, 5, 0, body_dwords=6)
        blob = dxbc.build_dxbc([("RDEF", rdef), ("ISGN", isgn), ("OSGN", osgn), ("SHEX", shex)])
        info = dxbc.parse_dxbc(blob)
        self.assertTrue(info.digest_ok)
        self.assertEqual(info.shader_model, "ps_5_0")
        self.assertEqual(info.chunk_tags, ("RDEF", "ISGN", "OSGN", "SHEX"))
        self.assertEqual(len(info.bindings), 2)
        self.assertEqual(info.bindings[0].name, "g_hdr")
        self.assertEqual(info.bindings[0].kind, "texture")
        self.assertEqual(info.bindings[0].bind_count, 1)
        self.assertEqual(info.bindings[1].bind_point, 4)
        self.assertEqual([p.semantic for p in info.inputs], ["SV_Position", "TEXCOORD"])
        self.assertEqual([p.semantic for p in info.outputs], ["SV_Target"])

    def test_checksum_golden_vectors_both_padding_branches(self) -> None:
        # Pinned golden DXBC modified-MD5 digests covering both padding branches:
        #   rem = (len - 20) % 64 = 48 (< 56 single final block)
        #   rem = (len - 20) % 64 = 60 (>= 56 two final blocks)
        short_blob = dxbc.build_dxbc([("SHEX", _make_shex_chunk(0, 5, 0, body_dwords=4))])
        long_blob = dxbc.build_dxbc([("SHEX", _make_shex_chunk(5, 5, 0, body_dwords=7))])
        self.assertEqual((len(short_blob) - 20) % dxbc.MD5_BLOCK_SIZE, 48)
        self.assertEqual((len(long_blob) - 20) % dxbc.MD5_BLOCK_SIZE, 60)
        self.assertEqual(short_blob[4:20].hex(), "b26dd664fcc5b8e1a189c9da6969e5a4")
        self.assertEqual(long_blob[4:20].hex(), "61871021a864ffeebe73c853c19f56cf")
        self.assertTrue(dxbc.parse_dxbc(short_blob).digest_ok)
        self.assertTrue(dxbc.parse_dxbc(long_blob).digest_ok)

    def test_checksum_covers_both_padding_branches_and_detects_tamper(self) -> None:
        # Exercise both rem < 56 and rem >= 56 in compute_dxbc_checksum.
        seen_short = False
        seen_long = False
        for extra_bytes in range(0, 68, 4):
            shex = _make_shex_chunk(5, 5, 0, body_dwords=2 + extra_bytes // 4)
            blob = dxbc.build_dxbc([("SHEX", shex)])
            rem = (len(blob) - 20) % dxbc.MD5_BLOCK_SIZE
            if rem < dxbc.MD5_PAD_CUTOFF:
                seen_short = True
            else:
                seen_long = True
            self.assertTrue(dxbc.parse_dxbc(blob).digest_ok)
            tampered = bytearray(blob)
            tampered[-1] ^= 0x01
            self.assertFalse(dxbc.parse_dxbc(bytes(tampered)).digest_ok)
        self.assertTrue(seen_short and seen_long)

    def test_parse_rejects_malformed_containers(self) -> None:
        with self.assertRaises(ValueError):
            dxbc.parse_dxbc(b"NOPE" + b"\x00" * 32)
        valid = dxbc.build_dxbc([("SHEX", _make_shex_chunk(0, 5, 0))])
        with self.assertRaises(ValueError):
            dxbc.parse_dxbc(valid[:-4])

    def test_pgso12_splice_updates_prefix_and_preserves_other_stages(self) -> None:
        isgn_blob = dxbc.build_dxbc([("ISGN", _make_sgn_chunk([("POSITION", 0, 0, 0x7)]))])
        vs_blob = dxbc.build_dxbc([("SHEX", _make_shex_chunk(1, 5, 0, body_dwords=4))])
        ps_old = dxbc.build_dxbc([("SHEX", _make_shex_chunk(0, 5, 0, body_dwords=4))])
        ps_new = dxbc.build_dxbc([("SHEX", _make_shex_chunk(0, 5, 0, body_dwords=12))])
        container = _make_synthetic_pgso12(isgn_blob, vs_blob, ps_old)

        slots = dxbc.find_pgso12_stages(container)
        self.assertEqual([s.len_width for s in slots], [8, 4, 4])

        patched = dxbc.splice_pgso12_stage(container, 2, ps_new)
        new_slots = dxbc.find_pgso12_stages(patched)
        self.assertEqual(len(new_slots), 3)
        self.assertEqual(new_slots[0].dxbc_size, len(isgn_blob))
        self.assertEqual(new_slots[1].dxbc_size, len(vs_blob))
        self.assertEqual(new_slots[2].dxbc_size, len(ps_new))
        spliced_ps = patched[new_slots[2].dxbc_offset : new_slots[2].dxbc_offset + new_slots[2].dxbc_size]
        self.assertEqual(spliced_ps, ps_new)
        self.assertTrue(dxbc.parse_dxbc(spliced_ps).digest_ok)

    def test_pgso12_splice_refuses_bad_checksum(self) -> None:
        isgn_blob = dxbc.build_dxbc([("ISGN", _make_sgn_chunk([("POSITION", 0, 0, 0x7)]))])
        vs_blob = dxbc.build_dxbc([("SHEX", _make_shex_chunk(1, 5, 0))])
        ps_old = dxbc.build_dxbc([("SHEX", _make_shex_chunk(0, 5, 0))])
        container = _make_synthetic_pgso12(isgn_blob, vs_blob, ps_old)
        bad = bytearray(ps_old)
        bad[-1] ^= 0x80
        with self.assertRaises(ValueError):
            dxbc.splice_pgso12_stage(container, 2, bytes(bad))

    def test_emit_cpp_header_and_cli_verify(self) -> None:
        blob = dxbc.build_dxbc([("RDEF", _make_rdef_chunk(0x4353, 5, 0, [])), ("SHEX", _make_shex_chunk(5, 5, 0))])
        hdr = dxbc.emit_cpp_header("xegtao_prefilter", blob)
        self.assertIn("#ifndef TGWV2_SHADER_XEGTAO_PREFILTER_HPP", hdr)
        self.assertIn(f"inline constexpr std::array<unsigned char, {len(blob)}U> kXegtaoPrefilterDxbc = {{", hdr)
        self.assertEqual(hdr, dxbc.emit_cpp_header("xegtao_prefilter", blob))
        with self.assertRaises(ValueError):
            dxbc.emit_cpp_header("BadName", blob)

        with tempfile.TemporaryDirectory() as tmp:
            dxbc_path = Path(tmp) / "test.dxbc"
            hpp_path = Path(tmp) / "test.hpp"
            dxbc_path.write_bytes(blob)
            self.assertEqual(dxbc.main(["verify", str(dxbc_path), "--expect-model", "cs_5_0", "--require-code"]), 0)
            self.assertEqual(dxbc.main(["verify", str(dxbc_path), "--expect-model", "ps_5_0"]), 1)
            self.assertEqual(
                dxbc.main(["emit-header", str(dxbc_path), "--symbol", "xegtao_prefilter", "--out", str(hpp_path)]),
                0,
            )
            self.assertEqual(hpp_path.read_text(encoding="utf-8"), hdr)

    def test_graphics_abi_and_hlslc_hygiene(self) -> None:
        abi_hpp = (REPO_ROOT / "engine/graphics/d3d12_abi.hpp").read_text(encoding="utf-8")
        hlslc_cpp = (REPO_ROOT / "engine/graphics/hlslc.cpp").read_text(encoding="utf-8")
        self.assertIn("#ifndef TGWV2_D3D12_ABI_HPP", abi_hpp)
        self.assertIn("make_uav_barrier", abi_hpp)
        self.assertIn("LOAD_LIBRARY_SEARCH_SYSTEM32", hlslc_cpp)
        for forbidden in ("0x0105", "0x03C0", "SHADERS.MEG", "ClientG64", "GetEnvironment"):
            self.assertNotIn(forbidden, abi_hpp)
            self.assertNotIn(forbidden, hlslc_cpp)
        for script_rel in ("tools/engine/compile-shaders", "tools/engine/build-graphics", "tools/engine/test-graphics"):
            script = (REPO_ROOT / script_rel).read_text(encoding="utf-8")
            self.assertNotIn(".game-run-active", script)
            self.assertIn('scratch=$(mktemp -d "$parent/', script)
            self.assertIn('$(realpath -e -- "$parent")', script)
            if script_rel.endswith("build-graphics"):
                self.assertEqual(script.count('bash "$root/tools/engine/compile-shaders"'), 1)
                outputs = re.findall(r'"\$shader_out/(\w+)\.hpp"', script)
                self.assertEqual(outputs[-1], "embedded_shaders_gen")
                self.assertEqual(len(set(outputs[:-1])), 7)
                self.assertEqual(outputs[:-1], re.findall(r'^#include "(\w+)\.hpp"', script, re.MULTILINE))
                self.assertIn("! -L $dest", script)
            else:
                self.assertIn("w_prefix=$scratch/prefix", script)
                self.assertEqual(script.count('WINEPREFIX="$w_prefix" WINESERVER="$wineserver_bin"'), 3)
                self.assertIn('"$wineserver_bin" -k', script)
                self.assertIn('"$wineserver_bin" -w', script)
                self.assertNotIn("pgrep", script)

    def test_kelvin_tint_hlsl_6500_to_6601_numeric_regression(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_neutral_tempchromaluma_ps.hlsl").read_text(encoding="utf-8")
        evaluator = _parse_hlsl_kelvin_tint(hlsl)
        rgb_6500 = evaluator(6500.0)
        rgb_6600 = evaluator(6600.0)
        rgb_6601 = evaluator(6601.0)
        rgb_5500 = evaluator(5500.0)
        rgb_8000 = evaluator(8000.0)

        self.assertAlmostEqual(rgb_6500[0], 1.0, places=4)
        self.assertAlmostEqual(rgb_6500[1], 0.9965, delta=0.005)
        self.assertAlmostEqual(rgb_6500[2], 0.9806, delta=0.005)
        for ch in rgb_6600:
            self.assertAlmostEqual(ch, 1.0, delta=0.005)
        self.assertAlmostEqual(rgb_6601[0], 1.0, places=4)
        self.assertAlmostEqual(rgb_6601[1], 0.9869, delta=0.005)
        self.assertAlmostEqual(rgb_6601[2], 1.0, places=4)
        self.assertLessEqual(max(abs(a - b) for a, b in zip(rgb_6600, rgb_6601, strict=True)), 0.02)
        self.assertGreater(rgb_5500[0], rgb_5500[1])
        self.assertGreater(rgb_5500[1], rgb_5500[2])
        self.assertGreater(rgb_5500[2], 0.80)
        self.assertGreater(rgb_8000[2], rgb_8000[1])
        self.assertGreater(rgb_8000[1], rgb_8000[0])
        self.assertGreater(rgb_8000[0], 0.80)

    def test_xegtao_hlsl_contract(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")
        for needle in (
            "register(t0)",
            "register(t5)",
            "register(t6)",
            "register(s3)",
            "register(s10)",
            "register(b0)",
            "register(b1)",
            "register(b4)",
            "float4 g_pf_pad0[3];",
            "float4 g_light0_vec;",
            "float4 g_light0_diff;",
            "float4 g_pf_pad5[27];",
            "float4 g_day_night;",
            "float4 g_pf_pad33;",
            "float4 g_pf_pad36[16];",
            "float4 g_pd_pad0[24];",
            "float4 g_proj_tex3;",
            "SV_POSITION",
            "TEXCOORD0",
            "TEXCOORD1",
            "SV_TARGET0",
            "lerp(1.0f, ao, fow_alpha)",
        ):
            self.assertIn(needle, hlsl)
        self.assertNotIn(".Sample(", hlsl)
        for forbidden in ("SHADERS.MEG", "ClientG64", "Intel", "XeGTAO.hlsli"):
            self.assertNotIn(forbidden, hlsl)

        ps_body = hlsl.split("float4 ps_main(", 1)[1]
        first_if = ps_body.index("if (")
        for deriv in ("ddx(input.uv)", "ddy(input.uv)", "ddx(input.view_ray)", "ddy(input.view_ray)"):
            self.assertLess(ps_body.index(deriv), first_if)

        # Verify GlyphX world-unit AORadius upper clamp covers real map radii (> 200 world units).
        m_rad = re.search(r"float radius_w = clamp\(g_ao_radius,\s*([0-9.]+)f,\s*([0-9.]+)f\);", hlsl)
        if m_rad is None:
            self.fail("radius_w clamp not found in XeGTAO HLSL")
        self.assertGreaterEqual(float(m_rad.group(2)), 200.0)

    def test_contact_visibility(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")
        self.assertEqual(re.findall(r"float4 ps_(\w+)\(", hlsl), ["main"])
        self.assertLess(hlsl.index("ao *= contact_visibility("), hlsl.index("lerp(1.0f, ao, fow_alpha)"))
        for needle in (
            "edge <= 0.0f",
            "float gap = -caster_depth - point_v.z;",
            "hit * edge * fog_visibility(caster_v)",
            "smoothstep(0.45f, 1.0f, t / reach)",
            "daylight <= 0.0f",
            "dot(n_v, light_v)",
            "1.0f - daylight * facing * receiver * response",
            "float clear = saturate(1.0f - blocker);",
            "return kContactStrength * (1.0f - clear * sqrt(clear));",
            "1.0f - smoothstep(thickness * 0.65f, thickness, gap)",
            "float single_hit = i < 10 ? hit : 0.0f;",
            "max(single_hit, paired_hit)",
            "abs(caster_depth - previous_depth) <= 3.0f * footprint",
            "continuous ? min(hit, previous_hit) * extension : 0.0f",
            "1.0f - smoothstep(2.0f * footprint, 4.0f * footprint, slope)",
        ):
            self.assertIn(needle, hlsl)
        constants = {k: float(v) for k, v in re.findall(r"static const float (k\w+) = ([0-9.]+)f;", hlsl)}
        self.assertEqual(constants["kContactStrength"], 0.90)
        self.assertEqual(constants["kReachLimit"], 360.0)
        self.assertEqual(constants["kReachPixels"], 40.0)
        trace = hlsl.split("float contact_lane(")[1].split("float contact_visibility(")[0]
        # The paired extension must use the same fogged hit as the near trace.
        self.assertEqual(re.findall(r"\bprevious_hit\s*=\s*([^;]+);", trace), ["0.0f", "hit"])
        taps = re.findall(r"i < (\d+);", trace)
        spacing = re.findall(r"reach \* ([0-9.]+)f", trace)
        thickness = re.findall(r"thickness = max\(footprint \* 3.0f, reach \* ([0-9.]+)f", hlsl)
        self.assertEqual(taps, ["20"])
        self.assertEqual(constants["kReachPixels"] * float(spacing[0]), 2.0)
        self.assertAlmostEqual(constants["kReachPixels"] * float(thickness[0]), 7.6)

    def test_combined_visibility_floor(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")
        shade = re.sub(r"//[^\n]*", "", hlsl.split("float4 ps_main(")[1])
        blend = re.search(
            r"ao\s*\*=\s*contact_visibility\([^;]+\);\s*"
            r"ao\s*=\s*max\(ao,\s*([0-9.]+)f\);\s*"
            r"float ao_masked\s*=\s*lerp\(1\.0f,\s*ao,\s*fow_alpha\);",
            shade,
        )
        if not blend:
            self.fail("Expected a visibility floor after contact and before fog")
        floor = float(blend[1])
        # A deep bowl may reach the ambient minimum; ordinary contact must stay darker than lit ground.
        self.assertAlmostEqual(max(0.22 * 0.1, floor), 0.22)
        self.assertAlmostEqual(max(0.8 * 0.5, floor), 0.4)

    def test_contact_receiver_guard(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")
        contact, shade = hlsl.split("float4 ps_main(")
        trace = contact.split("float contact_response(")[1]
        self.assertIn("float t = (float(i) + phase) * (reach * 0.05f);", trace)
        self.assertNotIn("noise_step", trace)
        self.assertIn("effective_radius_w, noise_step);", shade)
        self.assertIn("contact_visibility(pos_v, n_v, world_per_px, far_z, slope)", shade)
        self.assertIn("float bias = footprint * 0.40f + t * 0.025f;", trace)
        # Gate the receiver once before the loop; a vertical face can still cast onto a road.
        loop, setup = trace.split("float contact_visibility(")
        self.assertIn("float receiver = smoothstep(0.25f, 0.60f, dot(n_v, g_view_inv2.xyz));", setup)
        self.assertIn("if (receiver <= 0.0f || facing <= 0.0f", setup)
        self.assertNotIn("receiver", loop)
        self.assertLess(setup.index("if (receiver <="), setup.index("contact_lane("))
        self.assertNotIn("g_normal_tex", trace)
        self.assertNotRegex(shade, r"\breceiver\b")

    def test_split_independent_histories(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")
        lane, setup = hlsl.split("float contact_lane(")[1].split("float contact_visibility(")
        for field in ("blocker", "previous_hit", "previous_depth"):
            self.assertIn(f"float {field} = 0.0f;", lane)
        self.assertIn("return contact_response(blocker);", lane)
        self.assertNotIn("contact_response(", setup)
        call = "contact_lane(origin, light_v, footprint, far_z, reach, extension, "
        self.assertEqual(setup.count("contact_lane("), 2)
        self.assertIn(f"float early = {call}0.375f);", setup)
        self.assertIn(f"float late = {call}0.875f);", setup)
        self.assertIn("response = 0.5f * (early + late);", setup)

    def test_contact_shadow_world_scale(self) -> None:
        # The trace moved from the shadow mask to AO. Read the footprint and
        # distance coefficients from the shader rather than mirroring its tuning.
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")

        def coefficients(pattern: str) -> tuple[float, ...]:
            match = re.search(pattern.replace("#", r"([0-9.]+)f"), hlsl)
            if not match:
                self.fail(f"contact scale expression missing: {pattern}")
            return tuple(map(float, match.groups()))

        (pixels,) = coefficients("kReachPixels = #;")
        (limit,) = coefficients("kReachLimit = #;")
        (lift,) = coefficients(r"origin = pos_v \+ n_v \* \(# \* footprint\);")
        bias, growth = coefficients(r"bias = footprint \* # \+ t \* #;")
        floor, ratio = coefficients(r"thickness = max\(footprint \* #, reach \* #\);")
        (ramp,) = coefficients(r"smoothstep\(bias, bias \+ footprint \* #, gap\)")
        (fade,) = coefficients(r"smoothstep\(thickness \* #, thickness, gap\)")
        self.assertIn("min(kReachPixels * footprint, kReachLimit)", hlsl)
        for footprint in (0.5, 3.0, 6.0, 10.0, 12.0):
            reach = min(limit, pixels * footprint)
            thickness = max(floor * footprint, ratio * reach)
            mid_bias = bias * footprint + growth * 0.5 * reach
            self.assertGreaterEqual(reach / footprint, 12.0)
            self.assertGreater(thickness, lift * footprint + mid_bias)
            self.assertLess(mid_bias + ramp * footprint, thickness * fade)

    def test_xegtao_hlsl_arc_integral_regression(self) -> None:
        # Parse and evaluate the actual gtao_arc_integral formula from the HLSL source.
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_xegtao_ps.hlsl").read_text(encoding="utf-8")
        arc_fn = _parse_hlsl_gtao_arc_integral(hlsl)
        half_pi = math.pi * 0.5
        quarter_pi = math.pi * 0.25
        self.assertAlmostEqual(arc_fn(-half_pi, 0.0) + arc_fn(half_pi, 0.0), 1.0, places=6)
        self.assertAlmostEqual(
            arc_fn(-quarter_pi, quarter_pi) + arc_fn(half_pi, quarter_pi),
            0.25 * math.sqrt(2.0) * (2.0 + quarter_pi),
            places=6,
        )
        for n_deg in (-80, -45, -15, 0, 15, 45, 80):
            n_angle = math.radians(n_deg)
            h1_max = max(n_angle - half_pi, -half_pi)
            h2_max = min(n_angle + half_pi, half_pi)
            unocc = arc_fn(h1_max, n_angle) + arc_fn(h2_max, n_angle)
            unocc_sym = arc_fn(max(-n_angle - half_pi, -half_pi), -n_angle) + arc_fn(
                min(-n_angle + half_pi, half_pi), -n_angle
            )
            self.assertGreater(unocc, 0.05)
            self.assertAlmostEqual(unocc, unocc_sym, places=6)
            self.assertAlmostEqual((arc_fn(0.0, n_angle) + arc_fn(0.0, n_angle)) / unocc, 0.0, places=6)
            mid_vis = (arc_fn(h1_max * 0.5, n_angle) + arc_fn(h2_max * 0.5, n_angle)) / unocc
            self.assertGreater(mid_vis, 0.0)
            self.assertLess(mid_vis, 1.0)
        self.assertAlmostEqual(
            (arc_fn(-half_pi, 0.0) + arc_fn(0.0, 0.0)) / (arc_fn(-half_pi, 0.0) + arc_fn(half_pi, 0.0)),
            0.5,
            places=6,
        )

    def test_shadow_mask_hlsl_contract(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_shadow_mask_ps.hlsl").read_text(encoding="utf-8")
        for needle in (
            "register(t3)",
            "register(t5)",
            "register(t6)",
            "register(s3)",
            "register(b0)",
            "register(b4)",
            "float4 g_pf_pad0[3];",
            "float4 g_pf_pad4[35];",
            "float4 g_pf_pad43[8];",
            "float4 g_pd_pad0[28];",
            "float4 g_pd_pad32[4];",
            "TEXCOORD0",
            "TEXCOORD1",
            "TEXCOORD2",
            "SV_TARGET0",
            "float3 to_sun_w = (raw_light_w.z >= 0.0f) ? raw_light_w : -raw_light_w;",
            "biased_w.xy += to_sun_w.xy *",
            "float sm_z = saturate(dot(pw4, g_world_to_shadow2) * inv_w);",
            "float out_vis = lerp(shadow_floor, 1.0f, pcf_vis);",
        ):
            self.assertIn(needle, hlsl)
        self.assertNotIn(".Sample(", hlsl)
        self.assertNotIn("(-light_w.xy)", hlsl)
        self.assertNotIn("(-to_sun_w.xy)", hlsl)
        self.assertNotIn("contact", hlsl.lower())
        self.assertNotIn("g_proj_tex", hlsl)

    def test_shadow_mask_hlsl_vogel_regression(self) -> None:
        # Parse and verify vogel_disk_offset directly from the HLSL source.
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_shadow_mask_ps.hlsl").read_text(encoding="utf-8")
        vogel_fn, golden = _parse_hlsl_vogel_disk(hlsl)
        self.assertAlmostEqual(golden, math.pi * (3.0 - math.sqrt(5.0)), delta=1e-5)
        taps = 16
        prev_r = 0.0
        sx, sy = 0.0, 0.0
        for idx in range(taps):
            ox, oy = vogel_fn(idx, taps, 0.0)
            r = math.hypot(ox, oy)
            self.assertGreater(r, prev_r)
            self.assertLess(r, 1.0)
            prev_r = r
            sx += ox
            sy += oy
        self.assertLess(math.hypot(sx / taps, sy / taps), 0.12)

    def test_motion_vectors_hlsl_contract(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_motion_vectors_cs.hlsl").read_text(encoding="utf-8")
        hpp = (REPO_ROOT / "engine/graphics/dx12_upscale_base.hpp").read_text(encoding="utf-8")
        for needle in (
            "cbuffer MotionVectorCB : register(b0)",
            "row_major float4x4 g_inv_view_proj_curr;",
            "row_major float4x4 g_view_proj_prev;",
            "register(t0)",
            "register(t1)",
            "register(t2)",
            "register(t3)",
            "register(t4)",
            "register(u0)",
            "register(u1)",
            "register(u2)",
            "[numthreads(8, 8, 1)]",
            "void cs_main(",
            "if (prev_clip.w > kMinClipW)",
        ):
            self.assertIn(needle, hlsl)
        self.assertNotIn("abs(prev_clip.w)", hlsl)
        for forbidden in ("SHADERS.MEG", "ClientG64", "amd_fidelityfx", "nvngx"):
            self.assertNotIn(forbidden, hlsl)
        self.assertIn("sizeof(MotionVectorConstants) == 176U", hpp)

    def test_motion_vectors_hlsl_reactive_regression(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_motion_vectors_cs.hlsl").read_text(encoding="utf-8")
        _, reactive_fn, reactive_max = _parse_hlsl_motion_vectors(hlsl)
        self.assertLessEqual(reactive_max, 0.90)
        self.assertAlmostEqual(reactive_fn((0.5, 0.5, 0.5), (0.5, 0.5, 0.5), 0.08), 0.0, places=6)
        self.assertAlmostEqual(reactive_fn((0.1, 0.1, 0.1), (5.0, 5.0, 5.0), 0.08), reactive_max, places=6)

    def test_motion_vectors_hlsl_reprojection_regression(self) -> None:
        hlsl = (REPO_ROOT / "engine/graphics/shaders/ww1_motion_vectors_cs.hlsl").read_text(encoding="utf-8")
        depth_fn, _, _ = _parse_hlsl_motion_vectors(hlsl)
        near_z, far_z = 1.0, 12000.0
        self.assertAlmostEqual(depth_fn(near_z / far_z, near_z, far_z), 0.0, places=6)
        self.assertAlmostEqual(depth_fn(1.0, near_z, far_z), 1.0, places=6)
        y_scale = 1.0 / math.tan(math.radians(45.0) * 0.5)
        x_scale, z_scale = y_scale / (16.0 / 9.0), far_z / (near_z - far_z)
        for wx, wy, wz in ((120.0, -40.0, -350.0), (-260.0, 90.0, -900.0), (0.0, 0.0, -2400.0)):
            ndc_z_hlsl = depth_fn((-wz) / far_z, near_z, far_z)
            self.assertAlmostEqual(ndc_z_hlsl, (wz * z_scale + near_z * z_scale) / (-wz), places=5)
            rec_z = (near_z * z_scale) / (-ndc_z_hlsl - z_scale)
            rec_x = (((wx * x_scale) / (-wz)) * (-rec_z)) / x_scale
            rec_y = (((wy * y_scale) / (-wz)) * (-rec_z)) / y_scale
            self.assertAlmostEqual(
                0.5 * (((rec_x + 20.0) * x_scale) / (-rec_z)) + 0.5,
                0.5 * (((wx + 20.0) * x_scale) / (-wz)) + 0.5,
                places=5,
            )
            self.assertAlmostEqual(
                0.5 - 0.5 * (((rec_y - 5.0) * y_scale) / (-rec_z)),
                0.5 - 0.5 * (((wy - 5.0) * y_scale) / (-wz)),
                places=5,
            )


def _parse_hlsl_gtao_arc_integral(hlsl: str) -> Callable[[float, float], float]:
    m_fn = re.search(
        r"float\s+gtao_arc_integral\s*\(float\s+h,\s*float\s+n_angle\)\s*\{\s*"
        r"return\s+([0-9.]+)f\s*\*\s*\(-cos\(([0-9.]+)f\s*\*\s*h\s*-\s*n_angle\)\s*\+\s*"
        r"cos\(n_angle\)\s*\+\s*([0-9.]+)f\s*\*\s*h\s*\*\s*sin\(n_angle\)\);\s*\}",
        hlsl,
        re.S,
    )
    if m_fn is None:
        raise AssertionError("gtao_arc_integral formula not matched in XeGTAO HLSL")
    scale, c_cos, c_sin = float(m_fn.group(1)), float(m_fn.group(2)), float(m_fn.group(3))

    def evaluate(h: float, n_angle: float) -> float:
        return scale * (-math.cos(c_cos * h - n_angle) + math.cos(n_angle) + c_sin * h * math.sin(n_angle))

    return evaluate


def _parse_hlsl_vogel_disk(hlsl: str) -> tuple[Callable[[int, int, float], tuple[float, float]], float]:
    m_gold = re.search(r"static const float kGoldenAngle = ([0-9.]+)f;", hlsl)
    m_fn = re.search(
        r"float2\s+vogel_disk_offset\s*\(int\s+tap_idx,\s*int\s+tap_count,\s*float\s+rot_angle\)\s*\{\s*"
        r"float\s+r\s*=\s*sqrt\(\(float\(tap_idx\)\s*\+\s*([0-9.]+)f\)\s*/\s*float\(tap_count\)\);\s*"
        r"float\s+theta\s*=\s*float\(tap_idx\)\s*\*\s*kGoldenAngle\s*\+\s*rot_angle;\s*"
        r"return\s+float2\(cos\(theta\),\s*sin\(theta\)\)\s*\*\s*r;\s*\}",
        hlsl,
        re.S,
    )
    if m_gold is None or m_fn is None:
        raise AssertionError("vogel_disk_offset / kGoldenAngle not matched in shadow mask HLSL")
    golden = float(m_gold.group(1))
    bias = float(m_fn.group(1))

    def evaluate(tap_idx: int, tap_count: int, rot_angle: float) -> tuple[float, float]:
        r = math.sqrt((tap_idx + bias) / tap_count)
        theta = tap_idx * golden + rot_angle
        return (math.cos(theta) * r, math.sin(theta) * r)

    return evaluate, golden


def _parse_hlsl_motion_vectors(
    hlsl: str,
) -> tuple[
    Callable[[float, float, float], float],
    Callable[[tuple[float, float, float], tuple[float, float, float], float], float],
    float,
]:
    m_floor = re.search(r"static const float kLumaFloor = ([0-9.]+)f;", hlsl)
    m_scale = re.search(r"static const float kReactiveScale = ([0-9.]+)f;", hlsl)
    m_max = re.search(r"static const float kReactiveMax = ([0-9.]+)f;", hlsl)
    m_depth = re.search(
        r"float\s+linear_depth_to_ndc_z\s*\(float\s+lin_depth,\s*float\s+near_p,\s*float\s+far_p\)\s*\{\s*"
        r"float\s+view_z\s*=\s*-lin_depth\s*\*\s*far_p;\s*"
        r"return\s+saturate\(\(far_p\s*/\s*\(far_p\s*-\s*near_p\)\)\s*\*\s*"
        r"\(1\.0f\s*\+\s*near_p\s*/\s*min\(view_z,\s*-near_p\)\)\);\s*\}",
        hlsl,
        re.S,
    )
    if m_floor is None or m_scale is None or m_max is None or m_depth is None:
        raise AssertionError("Motion-vector HLSL formulas/constants not matched")
    luma_floor, react_scale, react_max = float(m_floor.group(1)), float(m_scale.group(1)), float(m_max.group(1))

    def depth_to_ndc(lin_depth: float, near_p: float, far_p: float) -> float:
        view_z = -lin_depth * far_p
        val = (far_p / (far_p - near_p)) * (1.0 + near_p / min(view_z, -near_p))
        return max(0.0, min(1.0, val))

    def eval_reactive(pre: tuple[float, float, float], post: tuple[float, float, float], thresh: float) -> float:
        pre_l = 0.2126 * max(pre[0], 0.0) + 0.7152 * max(pre[1], 0.0) + 0.0722 * max(pre[2], 0.0)
        post_l = 0.2126 * max(post[0], 0.0) + 0.7152 * max(post[1], 0.0) + 0.0722 * max(post[2], 0.0)
        delta = abs(post_l - pre_l) / max(pre_l + luma_floor, luma_floor)
        return max(0.0, min(react_max, (delta - thresh) * react_scale))

    return depth_to_ndc, eval_reactive, react_max


KELVIN_MID = 6600.0
KELVIN_BLUE_MIN = 1900.0


def _parse_hlsl_kelvin_tint(hlsl: str) -> Callable[[float], tuple[float, float, float]]:
    m_fn = re.search(r"float3\s+kelvin_tint\s*\(float\s+kelvin\)\s*\{(?P<body>.*?)\n\}", hlsl, re.S)
    if m_fn is None:
        raise AssertionError("kelvin_tint function not found in TempChromaLuma HLSL")
    body = m_fn.group("body")
    if re.search(r"\blog\s*\(", body) is not None:
        raise AssertionError("natural log() must not be used with base-2 Kelvin constants")
    m_g_lo = re.search(r"g\s*=\s*min\(\s*([0-9.]+)f\s*\*\s*(log2|log)\(max\(t,\s*1\.0f\)\)\s*-\s*([0-9.]+)f", body)
    m_r_hi = re.search(r"r\s*=\s*min\(\s*([0-9.]+)f\s*\*\s*safe_pow_pos\(tm60,\s*(-?[0-9.]+)f\)", body)
    m_g_hi = re.search(r"g\s*=\s*min\(\s*([0-9.]+)f\s*\*\s*safe_pow_pos\(tm60,\s*(-?[0-9.]+)f\)", body)
    m_b_lo = re.search(
        r"b\s*=\s*saturate\(\s*([0-9.]+)f\s*\*\s*(log2|log)\(max\(t\s*-\s*10\.0f,\s*1e-4f\)\)\s*-\s*([0-9.]+)f",
        body,
    )
    if m_g_lo is None or m_r_hi is None or m_g_hi is None or m_b_lo is None:
        raise AssertionError("Failed to parse kelvin_tint coefficients from HLSL source")

    g_lo_a, g_lo_fn, g_lo_b = float(m_g_lo.group(1)), m_g_lo.group(2), float(m_g_lo.group(3))
    r_hi_a, r_hi_p = float(m_r_hi.group(1)), float(m_r_hi.group(2))
    g_hi_a, g_hi_p = float(m_g_hi.group(1)), float(m_g_hi.group(2))
    b_lo_a, b_lo_fn, b_lo_b = float(m_b_lo.group(1)), m_b_lo.group(2), float(m_b_lo.group(3))
    log_g = math.log2 if g_lo_fn == "log2" else math.log
    log_b = math.log2 if b_lo_fn == "log2" else math.log

    def evaluate(kelvin: float) -> tuple[float, float, float]:
        k = max(1000.0, min(40000.0, kelvin))
        t = k * 0.01
        r, g = 1.0, 1.0
        if k <= KELVIN_MID:
            g = min(g_lo_a * log_g(max(t, 1.0)) - g_lo_b, 1.0)
        else:
            tm60 = max(t - 60.0, 1e-4)
            r = min(r_hi_a * (tm60**r_hi_p), 1.0)
            g = min(g_hi_a * (tm60**g_hi_p), 1.0)
        b = 1.0
        if k <= KELVIN_BLUE_MIN:
            b = 0.0
        elif k < KELVIN_MID:
            b = max(0.0, min(1.0, b_lo_a * log_b(max(t - 10.0, 1e-4)) - b_lo_b))
        return (max(r, 0.0), max(g, 0.0), b)

    return evaluate


if __name__ == "__main__":
    unittest.main()
