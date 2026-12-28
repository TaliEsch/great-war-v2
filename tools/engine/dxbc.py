#!/usr/bin/env python3
"""Pure-Python DXBC container verifier, modified-MD5 checksum, PGSO12 splicer, and C++ header emitter.

Works strictly on shader bytecode containers in memory or explicit paths; never touches game installs,
Steam, or archives. Used by tools/engine/compile-shaders and tools/engine/test_shaders.py.
"""

from __future__ import annotations

import argparse
import re
import struct
import sys
from dataclasses import dataclass
from pathlib import Path

DXBC_MAGIC = b"DXBC"
DXBC_HEADER_SIZE = 32
DXBC_VERSION = 1
MAX_DXBC_CHUNKS = 32
MD5_BLOCK_SIZE = 64
MD5_PAD_CUTOFF = 56
MD5_MASK32 = 0xFFFFFFFF

PGSO12_HEADER_SIZE = 24
PGSO12_VERSION = 3
LEN_PREFIX_U32 = 4
LEN_PREFIX_U64 = 8
RDEF_MIN_SIZE = 28
RDEF_BIND_STRIDE = 32
SGN_HEADER_SIZE = 8
SGN_ENTRY_SIZE = 24
SHEX_HEADER_SIZE = 8

RDEF_SHADER_TYPE_NAMES: dict[int, str] = {
    0xFFFF: "ps",
    0xFFFE: "vs",
    0x4753: "gs",
    0x4853: "hs",
    0x4453: "ds",
    0x4353: "cs",
}

SHADER_TYPE_NAMES: dict[int, str] = {
    0: "ps",
    1: "vs",
    2: "gs",
    3: "hs",
    4: "ds",
    5: "cs",
}

RESOURCE_TYPE_NAMES: dict[int, str] = {
    0: "cbuffer",
    1: "tbuffer",
    2: "texture",
    3: "sampler",
    4: "uav_rwtyped",
    5: "structured",
    6: "uav_rwstructured",
    7: "byteaddress",
    8: "uav_rwbyteaddress",
}

MD5_SHIFTS: tuple[int, ...] = (
    7,
    12,
    17,
    22,
    7,
    12,
    17,
    22,
    7,
    12,
    17,
    22,
    7,
    12,
    17,
    22,
    5,
    9,
    14,
    20,
    5,
    9,
    14,
    20,
    5,
    9,
    14,
    20,
    5,
    9,
    14,
    20,
    4,
    11,
    16,
    23,
    4,
    11,
    16,
    23,
    4,
    11,
    16,
    23,
    4,
    11,
    16,
    23,
    6,
    10,
    15,
    21,
    6,
    10,
    15,
    21,
    6,
    10,
    15,
    21,
    6,
    10,
    15,
    21,
)

MD5_TABLE: tuple[int, ...] = (
    0xD76AA478,
    0xE8C7B756,
    0x242070DB,
    0xC1BDCEEE,
    0xF57C0FAF,
    0x4787C62A,
    0xA8304613,
    0xFD469501,
    0x698098D8,
    0x8B44F7AF,
    0xFFFF5BB1,
    0x895CD7BE,
    0x6B901122,
    0xFD987193,
    0xA679438E,
    0x49B40821,
    0xF61E2562,
    0xC040B340,
    0x265E5A51,
    0xE9B6C7AA,
    0xD62F105D,
    0x02441453,
    0xD8A1E681,
    0xE7D3FBC8,
    0x21E1CDE6,
    0xC33707D6,
    0xF4D50D87,
    0x455A14ED,
    0xA9E3E905,
    0xFCEFA3F8,
    0x676F02D9,
    0x8D2A4C8A,
    0xFFFA3942,
    0x8771F681,
    0x6D9D6122,
    0xFDE5380C,
    0xA4BEEA44,
    0x4BDECFA9,
    0xF6BB4B60,
    0xBEBFBC70,
    0x289B7EC6,
    0xEAA127FA,
    0xD4EF3085,
    0x04881D05,
    0xD9D4D039,
    0xE6DB99E5,
    0x1FA27CF8,
    0xC4AC5665,
    0xF4292244,
    0x432AFF97,
    0xAB9423A7,
    0xFC93A039,
    0x655B59C3,
    0x8F0CCC92,
    0xFFEFF47D,
    0x85845DD1,
    0x6FA87E4F,
    0xFE2CE6E0,
    0xA3014314,
    0x4E0811A1,
    0xF7537E82,
    0xBD3AF235,
    0x2AD7D2BB,
    0xEB86D391,
)

MD5_ROUND1_END = 16
MD5_ROUND2_END = 32
MD5_ROUND3_END = 48
MD5_ROUNDS = 64

IDENT_RE = re.compile(r"^[a-z][a-z0-9_]{0,63}$")


@dataclass(frozen=True)
class ResourceBinding:
    name: str
    kind: str
    bind_point: int
    bind_count: int


@dataclass(frozen=True)
class SignatureParam:
    semantic: str
    index: int
    register: int
    mask: int


@dataclass(frozen=True)
class DxbcInfo:
    total_size: int
    digest_ok: bool
    shader_model: str
    chunk_tags: tuple[str, ...]
    bindings: tuple[ResourceBinding, ...]
    inputs: tuple[SignatureParam, ...]
    outputs: tuple[SignatureParam, ...]


@dataclass(frozen=True)
class PgsoStageSlot:
    len_offset: int
    len_width: int
    dxbc_offset: int
    dxbc_size: int


def _rotl32(val: int, shift: int) -> int:
    val &= MD5_MASK32
    return ((val << shift) | (val >> (32 - shift))) & MD5_MASK32


def _md5_step_fn(idx: int, b: int, c: int, d: int) -> tuple[int, int]:
    if idx < MD5_ROUND1_END:
        return (b & c) | ((~b & MD5_MASK32) & d), idx
    if idx < MD5_ROUND2_END:
        return (d & b) | ((~d & MD5_MASK32) & c), (5 * idx + 1) & 15
    if idx < MD5_ROUND3_END:
        return b ^ c ^ d, (3 * idx + 5) & 15
    return c ^ (b | (~d & MD5_MASK32)), (7 * idx) & 15


def _md5_transform(state: list[int], block: bytes) -> None:
    words = struct.unpack("<16I", block)
    a, b, c, d = state
    for idx in range(MD5_ROUNDS):
        f_val, g_idx = _md5_step_fn(idx, b, c, d)
        mixed = (a + f_val + MD5_TABLE[idx] + words[g_idx]) & MD5_MASK32
        a, d, c = d, c, b
        b = (b + _rotl32(mixed, MD5_SHIFTS[idx])) & MD5_MASK32
    state[0] = (state[0] + a) & MD5_MASK32
    state[1] = (state[1] + b) & MD5_MASK32
    state[2] = (state[2] + c) & MD5_MASK32
    state[3] = (state[3] + d) & MD5_MASK32


def compute_dxbc_checksum(payload_after_digest: bytes) -> bytes:
    """Compute the DXBC modified-MD5 digest over bytes [20:] of a DXBC container."""
    state = [0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476]
    length = len(payload_after_digest)
    bits = (length * 8) & MD5_MASK32
    hi_word = ((bits >> 2) | 1) & MD5_MASK32
    full_len = length & ~(MD5_BLOCK_SIZE - 1)
    for off in range(0, full_len, MD5_BLOCK_SIZE):
        _md5_transform(state, payload_after_digest[off : off + MD5_BLOCK_SIZE])
    rem = payload_after_digest[full_len:]
    tail = rem + b"\x80"
    if len(rem) >= MD5_PAD_CUTOFF:
        _md5_transform(state, tail + b"\x00" * (MD5_BLOCK_SIZE - len(tail)))
        final_block = struct.pack("<I", bits) + (b"\x00" * MD5_PAD_CUTOFF) + struct.pack("<I", hi_word)
    else:
        pad_zeros = MD5_PAD_CUTOFF - len(tail)
        final_block = struct.pack("<I", bits) + tail + (b"\x00" * pad_zeros) + struct.pack("<I", hi_word)
    _md5_transform(state, final_block)
    return struct.pack("<4I", *state)


def build_dxbc(chunks: list[tuple[str, bytes]]) -> bytes:
    """Build a valid, checksummed DXBC container from (4-char FourCC, payload) pairs."""
    if not chunks or len(chunks) > MAX_DXBC_CHUNKS:
        raise ValueError("DXBC chunk count out of range")
    offset = DXBC_HEADER_SIZE + 4 * len(chunks)
    offsets: list[int] = []
    body = bytearray()
    for tag, data in chunks:
        if len(tag) != LEN_PREFIX_U32 or not tag.isascii():
            raise ValueError(f"Invalid DXBC chunk tag: {tag!r}")
        offsets.append(offset)
        body += tag.encode("ascii") + struct.pack("<I", len(data)) + data
        offset += 8 + len(data)
    total_size = offset
    after_digest = struct.pack("<3I", DXBC_VERSION, total_size, len(chunks))
    after_digest += struct.pack(f"<{len(offsets)}I", *offsets) + bytes(body)
    digest = compute_dxbc_checksum(after_digest)
    return DXBC_MAGIC + digest + after_digest


def _read_cstr(buf: bytes, off: int) -> str:
    if off < 0 or off >= len(buf):
        return ""
    nul = buf.find(b"\x00", off)
    end = len(buf) if nul == -1 else nul
    return buf[off:end].decode("ascii", errors="replace")


def _parse_rdef(chunk: bytes) -> tuple[str, tuple[ResourceBinding, ...]]:
    if len(chunk) < RDEF_MIN_SIZE:
        raise ValueError("Truncated RDEF chunk")
    _cb_cnt, _cb_off, rb_cnt, rb_off, version_word, _flags, _creator = struct.unpack_from("<7I", chunk, 0)
    shader_type = (version_word >> 16) & 0xFFFF
    major = (version_word >> 8) & 0xFF
    minor = version_word & 0xFF
    prefix = RDEF_SHADER_TYPE_NAMES.get(shader_type, f"unk{shader_type}")
    model = f"{prefix}_{major}_{minor}"
    bindings: list[ResourceBinding] = []
    for idx in range(rb_cnt):
        pos = rb_off + idx * RDEF_BIND_STRIDE
        if pos + RDEF_BIND_STRIDE > len(chunk):
            raise ValueError("RDEF resource binding out of bounds")
        name_off, rtype, _ret, _dim, _samples, bind_pt, bind_cnt, _rflags = struct.unpack_from("<8I", chunk, pos)
        bindings.append(
            ResourceBinding(
                name=_read_cstr(chunk, name_off),
                kind=RESOURCE_TYPE_NAMES.get(rtype, f"type_{rtype}"),
                bind_point=bind_pt,
                bind_count=bind_cnt,
            )
        )
    return model, tuple(bindings)


def _parse_sgn(chunk: bytes) -> tuple[SignatureParam, ...]:
    if len(chunk) < SGN_HEADER_SIZE:
        raise ValueError("Truncated signature chunk")
    count, _unknown = struct.unpack_from("<2I", chunk, 0)
    params: list[SignatureParam] = []
    for idx in range(count):
        pos = SGN_HEADER_SIZE + idx * SGN_ENTRY_SIZE
        if pos + SGN_ENTRY_SIZE > len(chunk):
            raise ValueError("Signature entry out of bounds")
        name_off, sem_idx, _sys_val, _comp, reg, mask, _rw_mask = struct.unpack_from("<5IBB", chunk, pos)
        params.append(SignatureParam(semantic=_read_cstr(chunk, name_off), index=sem_idx, register=reg, mask=mask))
    return tuple(params)


def _parse_shex_model(chunk: bytes) -> str:
    if len(chunk) < SHEX_HEADER_SIZE:
        raise ValueError("Truncated SHDR/SHEX chunk")
    ver_token, _dword_len = struct.unpack_from("<2I", chunk, 0)
    shader_type = (ver_token >> 16) & 0xFFFF
    major = (ver_token >> 4) & 0xF
    minor = ver_token & 0xF
    prefix = SHADER_TYPE_NAMES.get(shader_type, f"unk{shader_type}")
    return f"{prefix}_{major}_{minor}"


def parse_dxbc(raw: bytes) -> DxbcInfo:
    """Parse and validate a DXBC container, verifying header bounds and modified-MD5 checksum."""
    if len(raw) < DXBC_HEADER_SIZE or raw[:4] != DXBC_MAGIC:
        raise ValueError("Missing DXBC header")
    version, total_size, chunk_count = struct.unpack_from("<3I", raw, 20)
    if version != DXBC_VERSION:
        raise ValueError(f"Unsupported DXBC version {version}")
    if total_size != len(raw):
        raise ValueError(f"DXBC total_size {total_size} != buffer length {len(raw)}")
    if chunk_count == 0 or chunk_count > MAX_DXBC_CHUNKS:
        raise ValueError(f"Invalid DXBC chunk count {chunk_count}")
    table_end = DXBC_HEADER_SIZE + 4 * chunk_count
    if table_end > len(raw):
        raise ValueError("DXBC chunk offset table out of bounds")
    offsets = struct.unpack_from(f"<{chunk_count}I", raw, DXBC_HEADER_SIZE)
    chunks: dict[str, bytes] = {}
    tags: list[str] = []
    for off in offsets:
        if off < table_end or off + 8 > len(raw):
            raise ValueError("DXBC chunk header out of bounds")
        tag = raw[off : off + 4].decode("ascii", errors="replace")
        size = struct.unpack_from("<I", raw, off + 4)[0]
        if off + 8 + size > len(raw):
            raise ValueError(f"DXBC chunk {tag} payload out of bounds")
        tags.append(tag)
        chunks[tag] = raw[off + 8 : off + 8 + size]
    digest_ok = raw[4:20] == compute_dxbc_checksum(raw[20:])
    model = ""
    bindings: tuple[ResourceBinding, ...] = ()
    if "RDEF" in chunks:
        model, bindings = _parse_rdef(chunks["RDEF"])
    if not model and "SHEX" in chunks:
        model = _parse_shex_model(chunks["SHEX"])
    if not model and "SHDR" in chunks:
        model = _parse_shex_model(chunks["SHDR"])
    inputs = _parse_sgn(chunks["ISGN"]) if "ISGN" in chunks else ()
    outputs = _parse_sgn(chunks["OSGN"]) if "OSGN" in chunks else ()
    return DxbcInfo(
        total_size=total_size,
        digest_ok=digest_ok,
        shader_model=model,
        chunk_tags=tuple(tags),
        bindings=bindings,
        inputs=inputs,
        outputs=outputs,
    )


def find_pgso12_stages(raw: bytes) -> list[PgsoStageSlot]:
    """Locate length-prefixed DXBC blobs inside a v3 .PGSO12 binary container."""
    if len(raw) < PGSO12_HEADER_SIZE:
        raise ValueError("Truncated .PGSO12 container")
    version = struct.unpack_from("<I", raw, 0)[0]
    if version != PGSO12_VERSION:
        raise ValueError(f"Unexpected .PGSO12 version {version}")
    slots: list[PgsoStageSlot] = []
    pos = PGSO12_HEADER_SIZE
    while True:
        hit = raw.find(DXBC_MAGIC, pos)
        if hit == -1 or hit + DXBC_HEADER_SIZE > len(raw):
            break
        ver, total_sz, cnt = struct.unpack_from("<3I", raw, hit + 20)
        if ver != DXBC_VERSION or total_sz < DXBC_HEADER_SIZE or hit + total_sz > len(raw) or cnt > MAX_DXBC_CHUNKS:
            pos = hit + 4
            continue
        if hit >= LEN_PREFIX_U64 and struct.unpack_from("<Q", raw, hit - LEN_PREFIX_U64)[0] == total_sz:
            slots.append(PgsoStageSlot(hit - LEN_PREFIX_U64, LEN_PREFIX_U64, hit, total_sz))
        elif hit >= LEN_PREFIX_U32 and struct.unpack_from("<I", raw, hit - LEN_PREFIX_U32)[0] == total_sz:
            slots.append(PgsoStageSlot(hit - LEN_PREFIX_U32, LEN_PREFIX_U32, hit, total_sz))
        else:
            raise ValueError(f"DXBC at offset {hit} lacks matching u32/u64 length prefix")
        pos = hit + total_sz
    return slots


def splice_pgso12_stage(raw: bytes, stage_index: int, replacement_dxbc: bytes) -> bytes:
    """Replace one length-prefixed DXBC stage inside a .PGSO12 container after validating the new blob."""
    info = parse_dxbc(replacement_dxbc)
    if not info.digest_ok:
        raise ValueError("Replacement DXBC checksum is invalid")
    slots = find_pgso12_stages(raw)
    if stage_index < 0 or stage_index >= len(slots):
        raise IndexError(f"stage_index {stage_index} out of range (found {len(slots)})")
    slot = slots[stage_index]
    prefix_fmt = "<Q" if slot.len_width == LEN_PREFIX_U64 else "<I"
    new_prefix = struct.pack(prefix_fmt, len(replacement_dxbc))
    return raw[: slot.len_offset] + new_prefix + replacement_dxbc + raw[slot.dxbc_offset + slot.dxbc_size :]


def _to_camel(snake: str) -> str:
    return "".join(part.capitalize() for part in snake.split("_") if part)


def emit_cpp_header(symbol_snake: str, dxbc_bytes: bytes) -> str:
    """Emit a deterministic clang-format/clang-tidy-clean C++20 header embedding a verified DXBC blob."""
    if not IDENT_RE.match(symbol_snake):
        raise ValueError(f"Invalid shader symbol name: {symbol_snake!r}")
    info = parse_dxbc(dxbc_bytes)
    if not info.digest_ok:
        raise ValueError("Refusing to emit header for DXBC with bad checksum")
    guard = f"TGWV2_SHADER_{symbol_snake.upper()}_HPP"
    const_name = f"k{_to_camel(symbol_snake)}Dxbc"
    rows: list[str] = []
    per_row = 16
    for off in range(0, len(dxbc_bytes), per_row):
        chunk = dxbc_bytes[off : off + per_row]
        rows.append("    " + ", ".join(f"0x{b:02X}U" for b in chunk) + ",")
    body = "\n".join(rows)
    return (
        f"#ifndef {guard}\n"
        f"#define {guard}\n"
        "\n"
        "#include <array>\n"
        "#include <cstddef>\n"
        "\n"
        "namespace tgwv2::shaders {\n"
        "\n"
        f"// Generated from authored HLSL ({info.shader_model or 'dxbc'}, {len(dxbc_bytes)} bytes).\n"
        f"inline constexpr std::array<unsigned char, {len(dxbc_bytes)}U> {const_name} = {{\n"
        f"{body}\n"
        "};\n"
        "\n"
        "} // namespace tgwv2::shaders\n"
        "\n"
        "#endif\n"
    )


def _cmd_verify(args: argparse.Namespace) -> int:
    data = Path(args.dxbc).read_bytes()
    info = parse_dxbc(data)
    if not info.digest_ok:
        print(f"FAIL {args.dxbc}: bad DXBC checksum", file=sys.stderr)
        return 1
    if args.expect_model and info.shader_model != args.expect_model:
        print(f"FAIL {args.dxbc}: model={info.shader_model} expected={args.expect_model}", file=sys.stderr)
        return 1
    if args.require_code and "SHEX" not in info.chunk_tags and "SHDR" not in info.chunk_tags:
        print(f"FAIL {args.dxbc}: missing SHDR/SHEX bytecode chunk", file=sys.stderr)
        return 1
    print(
        f"OK {args.dxbc}: model={info.shader_model} bytes={info.total_size} "
        f"chunks={','.join(info.chunk_tags)} bindings={len(info.bindings)}"
    )
    return 0


def _cmd_emit_header(args: argparse.Namespace) -> int:
    data = Path(args.dxbc).read_bytes()
    header = emit_cpp_header(args.symbol, data)
    out_path = Path(args.out)
    out_path.write_text(header, encoding="utf-8", newline="\n")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="DXBC container verifier and C++ header generator.")
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_ver = sub.add_parser("verify", help="Verify DXBC header, chunks, checksum, and shader model.")
    p_ver.add_argument("dxbc", help="Path to compiled .dxbc file")
    p_ver.add_argument("--expect-model", default="", help="Expected shader model (e.g. ps_5_0, cs_5_0)")
    p_ver.add_argument("--require-code", action="store_true", help="Require SHDR or SHEX bytecode chunk")
    p_ver.set_defaults(func=_cmd_verify)

    p_hdr = sub.add_parser("emit-header", help="Emit a C++20 header embedding a verified DXBC blob.")
    p_hdr.add_argument("dxbc", help="Path to verified .dxbc file")
    p_hdr.add_argument("--symbol", required=True, help="Lowercase snake_case symbol stem")
    p_hdr.add_argument("--out", required=True, help="Output .hpp path")
    p_hdr.set_defaults(func=_cmd_emit_header)

    parsed = parser.parse_args(argv)
    return int(parsed.func(parsed))


if __name__ == "__main__":
    raise SystemExit(main())
