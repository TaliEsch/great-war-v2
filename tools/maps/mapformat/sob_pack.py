"""Convert plain-text XML SOB layers to canonical binary CH SOB form with readback proof."""

import argparse
import hashlib
import json
import math
import os
import re
import struct
import time
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

import numpy as np

from tools.maps import mapio
from tools.twwf.validation import require

from . import ch, identity

BRANCH = 1 << 31
MASK32 = 0xFFFFFFFF
MAX_MICRO = 0xFF
MAX_STRING = 0xFFFF
MAX_DEPTH = 32
INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1
VECTOR_LEN = 3
COMPONENT_PAIR = 2
BOOL_BYTES = 1
GRID32_BYTES = 4
GRID64_BYTES = 8
GRID32_BITS = 32
GRID64_BITS = 64
PRIVATE_DIR_MODE = 0o700
PRIVATE_FILE_MODE = 0o600

# Standard Petroglyph ChunkFile identifiers used across SOB layers.
CHUNK_HEADER = 0
CHUNK_BOUNDS = 2
CHUNK_OBJECTS = 140
CHUNK_OBJECT = 125
CHUNK_OBJECT_META = 126
CHUNK_COMPONENT = 141
CHUNK_SPAWNER_COMP = -495378817 & MASK32
CHUNK_SPAWNER_LIST = 1
CHUNK_SPAWNER_OBJ = 2
CHUNK_SPAWNER_VARS = 3
CHUNK_SPAWNER_CHILD_COMP = 4
CHUNK_REGION_MAIN = 8032011
CHUNK_REGION_VARS = 8032012
CHUNK_REGION_GRID32 = 8032013
CHUNK_REGION_INSTANCES = 8032014
CHUNK_REGION_INSTANCE = 8032015
CHUNK_REGION_GRID64 = 8032016
CHUNK_REGION_INST_VARS = 8032111
CHUNK_REGION_INST_NAME = 8032112
CHUNK_POS_COMP = -280295719 & MASK32
CHUNK_NAME_COMP = 2053167279

MICRO_MAP_WIDTH = 13
MICRO_MAP_HEIGHT = 14
MICRO_MIN_BOUNDS = 145
MICRO_MAX_BOUNDS = 146
MICRO_OBJ_TYPE = 3
MICRO_OBJ_ID = 30
MICRO_OBJ_FACTION = 32
MICRO_SPAWN_TYPE = 11
MICRO_SPAWN_ID = 19
MICRO_SPAWN_FACTION = 37
MICRO_POS = 0
MICRO_NAME = 0
MICRO_REGION_W = 0
MICRO_REGION_H = 1
MICRO_REGION_CELL = 2
MICRO_REGION_BIT = 0

STRING_LEN = struct.Struct("<H")
INT32 = struct.Struct("<i")
FLOAT32 = struct.Struct("<f")
VEC3 = struct.Struct("<3f")
MICRO_HDR = struct.Struct("<BB")
WORD32 = np.dtype("<u4")
WORD64 = np.dtype("<u8")
PACKED_PREFIX = ch.PAIR.pack(ch.MAGIC, ch.SOB)
HEX_RE = re.compile(r"^[0-9A-Fa-f]*$")
EXPECTED_USER_DATA = "0, 0"
SIBLING_SUFFIXES_LOWER = (".ted", ".tga", "_shared.cpd", "_shared.gpd")


def is_binary(data):
    """Return True when raw SOB bytes begin with the canonical CH binary SOB prefix."""
    return isinstance(data, (bytes, bytearray, memoryview)) and bytes(data[: len(PACKED_PREFIX)]) == PACKED_PREFIX


def _chunk_id(element):
    raw_id = element.get("Id")
    require(raw_id is not None, "missing Chunk Id attribute")
    value = int(raw_id)
    require(INT32_MIN <= value <= MASK32, "Chunk Id out of 32-bit range")
    return value & MASK32


def _parse_float(token):
    value = float(token)
    require(math.isfinite(value), "non-finite SOB float")
    return value


def _pack_float32(token):
    value = _parse_float(token)
    try:
        packed = FLOAT32.pack(value)
    except OverflowError as err:
        raise ValueError(f"SOB float out of float32 range: {token!r}") from err
    require(math.isfinite(FLOAT32.unpack(packed)[0]), "SOB float overflowed float32")
    return packed


def _unpack_int32(payload, label):
    require(isinstance(payload, bytes) and len(payload) == INT32.size, f"bad Int32 payload for {label}")
    return INT32.unpack(payload)[0]


def _unpack_float32(payload, label):
    require(isinstance(payload, bytes) and len(payload) == FLOAT32.size, f"bad Float payload for {label}")
    value = FLOAT32.unpack(payload)[0]
    require(math.isfinite(value), f"non-finite Float payload for {label}")
    return value


def _unpack_vec3(payload, label):
    require(isinstance(payload, bytes) and len(payload) == VEC3.size, f"bad Vector3 payload for {label}")
    values = list(VEC3.unpack(payload))
    require(all(math.isfinite(v) for v in values), f"non-finite Vector3 payload for {label}")
    return values


def _encode_string_bytes(text):
    encoded = (text or "").encode("utf-8")
    require(len(encoded) <= MAX_STRING, "SOB string exceeds uint16 length")
    return STRING_LEN.pack(len(encoded)) + encoded


def _decode_string_bytes(payload):
    require(isinstance(payload, bytes) and len(payload) >= STRING_LEN.size, "truncated SOB string")
    (length,) = STRING_LEN.unpack_from(payload)
    require(len(payload) == STRING_LEN.size + length, "SOB string length mismatch")
    try:
        return payload[STRING_LEN.size :].decode("utf-8")
    except UnicodeDecodeError as err:
        raise ValueError("invalid UTF-8 in SOB string") from err


def _encode_micro_value(element):
    tag = element.tag
    text = element.text or ""
    if tag == "Bool":
        require(text in ("true", "false"), f"invalid Bool value: {text!r}")
        return b"\x01" if text == "true" else b"\x00"
    if tag == "Int32":
        value = int(text)
        require(INT32_MIN <= value <= INT32_MAX, "Int32 out of range")
        return INT32.pack(value)
    if tag == "Float":
        return _pack_float32(text)
    if tag in ("Vector3", "Facing"):
        parts = text.split()
        require(len(parts) == VECTOR_LEN, f"expected 3 components in {tag}")
        return b"".join(_pack_float32(tok) for tok in parts)
    if tag == "String":
        return _encode_string_bytes(text)
    raise ValueError(f"unsupported SOB microchunk value tag: {tag}")


def _encode_microchunks(children):
    out = bytearray()
    for mc in children:
        raw_id = mc.get("Id")
        require(raw_id is not None and len(mc) == 1, "invalid MicroChunk layout")
        mid = int(raw_id)
        require(0 <= mid <= MAX_MICRO, "MicroChunk Id out of uint8 range")
        payload = _encode_micro_value(mc[0])
        require(len(payload) <= MAX_MICRO, "MicroChunk payload exceeds uint8 length")
        out.extend(MICRO_HDR.pack(mid, len(payload)))
        out.extend(payload)
    return bytes(out)


def _decode_microchunks(payload):
    require(isinstance(payload, bytes), "expected bytes leaf for MicroChunks")
    pos = 0
    end = len(payload)
    items = []
    while pos < end:
        require(pos + MICRO_HDR.size <= end, "truncated MicroChunk header")
        mid, length = MICRO_HDR.unpack_from(payload, pos)
        pos += MICRO_HDR.size
        require(pos + length <= end, "truncated MicroChunk payload")
        items.append((mid, payload[pos : pos + length]))
        pos += length
    return items


def _encode_xml_raw(text):
    clean = (text or "").strip()
    require(len(clean) % 2 == 0 and HEX_RE.match(clean) is not None, "invalid Raw hex payload")
    return bytes.fromhex(clean)


def _encode_xml_chunk(element, depth=0):
    require(depth < MAX_DEPTH, "SOB chunk nesting too deep")
    cid = _chunk_id(element)
    children = list(element)
    if not children:
        return cid, b""
    tags = {child.tag for child in children}
    if tags == {"Chunk"}:
        return cid, [_encode_xml_chunk(child, depth + 1) for child in children]
    if tags == {"MicroChunk"}:
        return cid, _encode_microchunks(children)
    if tags == {"String"} and len(children) == 1:
        return cid, _encode_string_bytes(children[0].text)
    if tags == {"Raw"} and len(children) == 1:
        return cid, _encode_xml_raw(children[0].text)
    raise ValueError(f"unsupported child tags {sorted(tags)} in Chunk {cid}")


def _parse_xml_root(raw):
    require(not is_binary(raw), "expected text XML SOB, got binary CH SOB")
    require(b"<!DOCTYPE" not in raw and b"\0" not in raw, "expected UTF-8 XML SOB without DTD or NUL")
    root = ET.fromstring(raw.decode("utf-8-sig"))
    require(root.tag == "ChunkFile", "SOB XML root must be ChunkFile")
    chunks = []
    for child in root:
        if child.tag == "Header":
            user_data = child.find("UserData")
            require(
                len(child) == 1 and user_data is not None and (user_data.text or "").strip() == EXPECTED_USER_DATA,
                "unsupported SOB Header UserData",
            )
        elif child.tag == "Chunk":
            chunks.append(child)
        else:
            raise ValueError(f"unexpected top-level SOB XML element: {child.tag}")
    return chunks


def _region_dims(vars_payload):
    items = dict(_decode_microchunks(vars_payload))
    require(
        MICRO_REGION_W in items and MICRO_REGION_H in items and MICRO_REGION_CELL in items,
        "incomplete TERRAIN_REGION_VARS_CHUNK",
    )
    width = _unpack_int32(items[MICRO_REGION_W], "TERRAIN_REGION_WIDTH")
    height = _unpack_int32(items[MICRO_REGION_H], "TERRAIN_REGION_HEIGHT")
    cell = _unpack_float32(items[MICRO_REGION_CELL], "TERRAIN_REGION_CELLSIZE")
    require(width > 0 and height > 0 and cell > 0, "invalid region grid dimensions")
    return width, height, cell


def _declared_bits(instances_val):
    if isinstance(instances_val, bytes):
        require(len(instances_val) == 0, "non-empty leaf TERRAIN_REGION_INSTANCES_CHUNK")
        return []
    bits = []
    for inst_id, inst_children in instances_val:
        require(inst_id == CHUNK_REGION_INSTANCE and isinstance(inst_children, list), "invalid region instance chunk")
        vars_map = {cid: val for cid, val in inst_children}
        require(CHUNK_REGION_INST_VARS in vars_map, "missing region instance variables")
        mc = dict(_decode_microchunks(vars_map[CHUNK_REGION_INST_VARS]))
        require(MICRO_REGION_BIT in mc, "missing region instance bit index")
        bit = _unpack_int32(mc[MICRO_REGION_BIT], "TERRAIN_REGION_INSTANCE_BITINDEX")
        require(0 <= bit < GRID64_BITS, "region bit index out of range")
        bits.append(bit)
    return bits


def _compact_region_main(children):
    by_id = {cid: val for cid, val in children}
    if CHUNK_REGION_VARS not in by_id or CHUNK_REGION_GRID64 not in by_id:
        return children
    width, height, _ = _region_dims(by_id[CHUNK_REGION_VARS])
    grid_bytes = by_id[CHUNK_REGION_GRID64]
    require(isinstance(grid_bytes, bytes) and len(grid_bytes) == width * height * GRID64_BYTES, "bad 64-bit grid size")
    if grid_bytes.strip(b"\x00"):
        return children
    bits = _declared_bits(by_id.get(CHUNK_REGION_INSTANCES, b""))
    if any(bit >= GRID32_BITS for bit in bits):
        return children
    return [
        (CHUNK_REGION_GRID32, bytes(width * height * GRID32_BYTES)) if cid == CHUNK_REGION_GRID64 else (cid, val)
        for cid, val in children
    ]


def _apply_empty_grid_compaction(nodes):
    result = []
    for cid, val in nodes:
        if isinstance(val, list):
            if cid == CHUNK_REGION_MAIN:
                result.append((cid, _compact_region_main(val)))
            else:
                result.append((cid, _apply_empty_grid_compaction(val)))
        else:
            result.append((cid, val))
    return result


def encode_tree(nodes):
    """Serialize a validated binary ChunkFile tree into a canonical CH (0xFFFFFF01) SOB."""
    out = bytearray()

    def write(node, depth):
        require(depth < MAX_DEPTH, "SOB chunk nesting too deep")
        cid, val = node
        if isinstance(val, list):
            out.extend(ch.PAIR.pack(cid & MASK32, BRANCH | len(val)))
            for child in val:
                write(child, depth + 1)
        else:
            require(isinstance(val, bytes), "expected bytes leaf payload")
            out.extend(ch.PAIR.pack(cid & MASK32, len(val)))
            out.extend(val)

    for node in nodes:
        write(node, 0)
    return ch.encode(bytes(out), ch.SOB)


def _unpack_plain(plain):
    pos = 0
    end = len(plain)

    def read(depth):
        nonlocal pos
        require(depth < MAX_DEPTH and pos + ch.PAIR.size <= end, "malformed binary SOB chunk header")
        cid, raw = ch.PAIR.unpack_from(plain, pos)
        pos += ch.PAIR.size
        if raw >= BRANCH:
            count = raw - BRANCH
            return cid, [read(depth + 1) for _ in range(count)]
        require(pos + raw <= end, "truncated binary SOB leaf payload")
        payload = plain[pos : pos + raw]
        pos += raw
        return cid, payload

    roots = []
    while pos < end:
        roots.append(read(0))
    require(pos == end, "unconsumed trailing bytes in binary SOB")
    return roots


def unpack_tree(data):
    """Decode a canonical binary CH (0xFFFFFF01) SOB into its ordered (chunk_id, payload_or_children) tree."""
    return _unpack_plain(ch.decode(data, ch.SOB))


def _grid_array(cid, payload, width, height):
    cells = width * height
    if cid == CHUNK_REGION_GRID64:
        require(isinstance(payload, bytes) and len(payload) == cells * GRID64_BYTES, "64-bit region grid size mismatch")
        return np.frombuffer(payload, dtype=WORD64).reshape(height, width)
    if cid == CHUNK_REGION_GRID32:
        require(isinstance(payload, bytes) and len(payload) == cells * GRID32_BYTES, "32-bit region grid size mismatch")
        return np.frombuffer(payload, dtype=WORD32).astype(WORD64).reshape(height, width)
    raise ValueError(f"unexpected region grid chunk ID: {cid}")


def _verify_micro_value(val_el, bin_val):
    tag = val_el.tag
    txt = val_el.text or ""
    if tag == "String":
        require(_decode_string_bytes(bin_val) == txt, "String MicroChunk readback mismatch")
    elif tag == "Bool":
        require(len(bin_val) == BOOL_BYTES and bin_val[0] in (0, 1), "invalid binary Bool payload")
        require(txt in ("true", "false") and (bin_val[0] == 1) == (txt == "true"), "Bool MicroChunk readback mismatch")
    elif tag == "Int32":
        require(_unpack_int32(bin_val, "MicroChunk") == int(txt), "Int32 MicroChunk readback mismatch")
    elif tag == "Float":
        decoded = _unpack_float32(bin_val, "MicroChunk")
        require(FLOAT32.pack(decoded) == _pack_float32(txt), "Float MicroChunk readback mismatch")
    elif tag in ("Vector3", "Facing"):
        parts = txt.split()
        require(len(parts) == VECTOR_LEN, f"expected 3 components in {tag}")
        decoded = _unpack_vec3(bin_val, tag)
        for dv, tok in zip(decoded, parts, strict=True):
            require(FLOAT32.pack(dv) == _pack_float32(tok), f"{tag} MicroChunk readback mismatch")
    else:
        raise ValueError(f"unsupported SOB microchunk value tag: {tag}")


def _verify_microchunks(xml_children, bin_payload, stats):
    decoded = _decode_microchunks(bin_payload)
    require(len(decoded) == len(xml_children), "MicroChunk count mismatch")
    for mc, (bin_mid, bin_val) in zip(xml_children, decoded, strict=True):
        require(int(mc.get("Id")) == bin_mid and len(mc) == 1, "MicroChunk ID mismatch")
        _verify_micro_value(mc[0], bin_val)
        stats["microchunks"] += 1


def _verify_region_main(xml_el, bin_children, stats):
    xml_children = list(xml_el)
    require(len(xml_children) == len(bin_children), "TERRAIN_REGION_MAIN_CHUNK child count mismatch")
    dims = None
    inst_bits = []
    for xch, (bcid, bval) in zip(xml_children, bin_children, strict=True):
        xcid = _chunk_id(xch)
        if xcid == CHUNK_REGION_VARS:
            _verify_node(xch, (bcid, bval), stats)
            dims = _region_dims(bval)
        elif xcid in (CHUNK_REGION_GRID64, CHUNK_REGION_GRID32):
            require(dims is not None, "region grid before TERRAIN_REGION_VARS_CHUNK")
            require(bcid in (CHUNK_REGION_GRID64, CHUNK_REGION_GRID32), "unexpected binary region grid ID")
            require(len(xch) == 1 and xch[0].tag == "Raw", "expected Raw child in XML region grid")
            width, height, _ = dims
            xml_grid = _grid_array(xcid, _encode_xml_raw(xch[0].text), width, height)
            bin_grid = _grid_array(bcid, bval, width, height)
            require(np.array_equal(xml_grid, bin_grid), "region grid cell mismatch on readback")
            if bcid == CHUNK_REGION_GRID32 and xcid == CHUNK_REGION_GRID64:
                require(not xml_grid.any(), "non-empty 64-bit grid cannot compact to 32-bit")
            stats["grid_chunk_id"] = bcid
            stats["grid_cells"] = width * height
            stats["grid_nonzero"] = int(np.count_nonzero(bin_grid))
            stats["chunks"] += 1
        elif xcid == CHUNK_REGION_INSTANCES:
            _verify_node(xch, (bcid, bval), stats)
            inst_bits = _declared_bits(bval)
        else:
            _verify_node(xch, (bcid, bval), stats)
    if stats.get("grid_chunk_id") == CHUNK_REGION_GRID32:
        require(all(bit < GRID32_BITS for bit in inst_bits), "region bit >= 32 incompatible with 32-bit grid")


def _verify_node(xml_el, bin_node, stats):
    xcid = _chunk_id(xml_el)
    bcid, bval = bin_node
    require(xcid == bcid, f"Chunk ID mismatch: XML {xcid} vs binary {bcid}")
    stats["chunks"] += 1
    children = list(xml_el)
    if not children:
        require(bval == b"", f"expected empty leaf for Chunk {xcid}")
        return
    tags = {child.tag for child in children}
    if tags == {"Chunk"}:
        require(isinstance(bval, list) and len(bval) == len(children), f"subchunk count mismatch in Chunk {xcid}")
        if xcid == CHUNK_REGION_MAIN:
            _verify_region_main(xml_el, bval, stats)
            return
        for xch, bch in zip(children, bval, strict=True):
            _verify_node(xch, bch, stats)
        return
    require(isinstance(bval, bytes), f"expected leaf bytes for Chunk {xcid}")
    if tags == {"MicroChunk"}:
        _verify_microchunks(children, bval, stats)
    elif tags == {"String"} and len(children) == 1:
        require(_decode_string_bytes(bval) == (children[0].text or ""), f"String readback mismatch in Chunk {xcid}")
    elif tags == {"Raw"} and len(children) == 1:
        require(bval == _encode_xml_raw(children[0].text), f"Raw readback mismatch in Chunk {xcid}")
    else:
        raise ValueError(f"unsupported child tags {sorted(tags)} in Chunk {xcid}")


def verify_sob(xml_bytes, bin_bytes):
    """Independently read back a binary CH SOB and prove exact content equivalence with XML."""
    xml_chunks = _parse_xml_root(xml_bytes)
    plain = ch.decode(bin_bytes, ch.SOB)
    bin_chunks = _unpack_plain(plain)
    require(len(xml_chunks) == len(bin_chunks), "top-level chunk count mismatch")
    stats = {"chunks": 0, "microchunks": 0, "grid_chunk_id": None, "grid_cells": 0, "grid_nonzero": 0}
    for xch, bch in zip(xml_chunks, bin_chunks, strict=True):
        _verify_node(xch, bch, stats)
    return {
        "xml_bytes": len(xml_bytes),
        "bin_bytes": len(bin_bytes),
        "plain_bytes": len(plain),
        **stats,
        "verified": True,
    }


def pack_sob(xml_bytes, *, compact_empty_grid=True, verify=True):
    """Convert a UTF-8 XML SOB to canonical binary CH (0xFFFFFF01) form, verified by readback."""
    xml_chunks = _parse_xml_root(xml_bytes)
    tree = [_encode_xml_chunk(chunk) for chunk in xml_chunks]
    if compact_empty_grid:
        tree = _apply_empty_grid_compaction(tree)
    packed = encode_tree(tree)
    if verify:
        verify_sob(xml_bytes, packed)
    return packed


def _component_fields(children, comp_chunk_id):
    pos = None
    name = None
    for cid, val in children:
        if cid != comp_chunk_id or not isinstance(val, list) or len(val) < COMPONENT_PAIR:
            continue
        inner_id, inner_val = val[1]
        if inner_id == CHUNK_POS_COMP and isinstance(inner_val, bytes):
            mc = dict(_decode_microchunks(inner_val))
            require(MICRO_POS in mc, "missing POSITION_DATAPACK_CHUNK")
            pos = _unpack_vec3(mc[MICRO_POS], "POSITION_DATAPACK_CHUNK")
        elif inner_id == CHUNK_NAME_COMP and isinstance(inner_val, bytes):
            mc = dict(_decode_microchunks(inner_val))
            if MICRO_NAME in mc:
                name = _decode_string_bytes(mc[MICRO_NAME]) or None
    require(pos is not None, "missing object PositionComponent")
    return pos, name


def _extract_object(path_name, obj_children, parent, entries):
    meta_cid = CHUNK_OBJECT_META if parent is None else CHUNK_SPAWNER_VARS
    comp_cid = CHUNK_COMPONENT if parent is None else CHUNK_SPAWNER_CHILD_COMP
    type_mid = MICRO_OBJ_TYPE if parent is None else MICRO_SPAWN_TYPE
    id_mid = MICRO_OBJ_ID if parent is None else MICRO_SPAWN_ID
    faction_mid = MICRO_OBJ_FACTION if parent is None else MICRO_SPAWN_FACTION
    meta_bytes = next((val for cid, val in obj_children if cid == meta_cid and isinstance(val, bytes)), None)
    require(meta_bytes is not None, "missing SOB object metadata chunk")
    meta = dict(_decode_microchunks(meta_bytes))
    require(type_mid in meta and id_mid in meta, "incomplete SOB object metadata")
    idx = _unpack_int32(meta[id_mid], "MAP_OBJECT_EDITOR_ID")
    pos, name = _component_fields(obj_children, comp_cid)
    entry = {
        "id": f"{path_name}#{idx}",
        "parent": parent,
        "type": _decode_string_bytes(meta[type_mid]),
        "faction": (_decode_string_bytes(meta[faction_mid]) or None) if faction_mid in meta else None,
        "name": name,
        "xyz": pos,
    }
    entries.append(entry)
    return entry["id"]


def _extract_spawner_children(path_name, obj_children, parent_id, entries):
    for cid, val in obj_children:
        if cid != CHUNK_COMPONENT or not isinstance(val, list) or len(val) < COMPONENT_PAIR:
            continue
        inner_id, inner_val = val[1]
        if inner_id != CHUNK_SPAWNER_COMP or not isinstance(inner_val, list):
            continue
        for sub_id, sub_val in inner_val:
            if sub_id != CHUNK_SPAWNER_LIST or not isinstance(sub_val, list):
                continue
            for child_id, child_val in sub_val:
                require(child_id == CHUNK_SPAWNER_OBJ and isinstance(child_val, list), "bad spawner child")
                _extract_object(path_name, child_val, parent_id, entries)


def _extract_regions(tree):
    main = None
    for _cid, val in tree:
        if isinstance(val, list):
            for scid, sval in val:
                if scid == CHUNK_REGION_MAIN and isinstance(sval, list):
                    main = sval
    if main is None:
        return None, [], None
    by_id = {cid: val for cid, val in main}
    require(CHUNK_REGION_VARS in by_id, "missing TERRAIN_REGION_VARS_CHUNK")
    width, height, cell = _region_dims(by_id[CHUNK_REGION_VARS])
    grid_cid = CHUNK_REGION_GRID64 if CHUNK_REGION_GRID64 in by_id else CHUNK_REGION_GRID32
    require(grid_cid in by_id and isinstance(by_id[grid_cid], bytes), "missing binary region grid")
    cells = _grid_array(grid_cid, by_id[grid_cid], width, height)
    names = []
    insts = by_id.get(CHUNK_REGION_INSTANCES, b"")
    if isinstance(insts, bytes):
        require(len(insts) == 0, "non-empty leaf TERRAIN_REGION_INSTANCES_CHUNK")
    else:
        for inst_id, inst_children in insts:
            require(inst_id == CHUNK_REGION_INSTANCE and isinstance(inst_children, list), "bad region instance")
            name_bytes = next((v for c, v in inst_children if c == CHUNK_REGION_INST_NAME), None)
            require(name_bytes is not None, "missing region name")
            names.append(_decode_string_bytes(name_bytes))
    return {"columns": width, "rows": height, "cell": cell}, names, cells


def parse_binary_sob(path, data):
    """Read a binary CH SOB into the same summary dictionary produced by tools.maps.editor.parse_sob."""
    tree = unpack_tree(data)
    top = {cid: val for cid, val in tree}
    require(CHUNK_HEADER in top and CHUNK_BOUNDS in top, "missing required top-level SOB header or bounds")
    hdr = dict(_decode_microchunks(top[CHUNK_HEADER]))
    bnds = dict(_decode_microchunks(top[CHUNK_BOUNDS]))
    require(
        MICRO_MAP_WIDTH in hdr and MICRO_MAP_HEIGHT in hdr and MICRO_MIN_BOUNDS in bnds and MICRO_MAX_BOUNDS in bnds,
        "incomplete binary SOB header or bounds",
    )
    size = [
        _unpack_float32(hdr[MICRO_MAP_WIDTH], "MAP_WIDTH"),
        _unpack_float32(hdr[MICRO_MAP_HEIGHT], "MAP_HEIGHT"),
    ]
    lo = _unpack_vec3(bnds[MICRO_MIN_BOUNDS], "MAP_MIN_BOUNDS")[:2]
    hi = _unpack_vec3(bnds[MICRO_MAX_BOUNDS], "MAP_MAX_BOUNDS")[:2]
    require(all(0 < b - a <= limit for a, b, limit in zip(lo, hi, size, strict=True)), "invalid binary SOB bounds")
    grid, regions, _ = _extract_regions(tree)
    if grid is not None:
        require([grid["columns"] * grid["cell"], grid["rows"] * grid["cell"]] == size, "binary SOB grid/size mismatch")
    entries = []
    obj_list = top.get(CHUNK_OBJECTS, b"")
    if isinstance(obj_list, bytes):
        require(len(obj_list) == 0, "non-empty leaf Chunk 140")
    else:
        for cid, obj_children in obj_list:
            require(cid == CHUNK_OBJECT and isinstance(obj_children, list), "unexpected chunk in Chunk 140")
            parent_id = _extract_object(Path(path).name, obj_children, None, entries)
            _extract_spawner_children(Path(path).name, obj_children, parent_id, entries)
    require(len({obj["id"] for obj in entries}) == len(entries), "duplicate binary SOB editor ID")
    return {
        "file": Path(path).name,
        "sha256": hashlib.sha256(data).hexdigest(),
        "size": size,
        "bounds": [lo, hi],
        "region_grid": grid,
        "regions": regions,
        "objects": entries,
        "counts": dict(Counter(obj["type"] for obj in entries)),
    }


def _ensure_private_dir(root, rel_parts):
    cur = root
    for part in rel_parts:
        require(part not in ("", ".", ".."), "invalid relative output directory")
        cur = cur / part
        if not cur.exists() and not cur.is_symlink():
            os.mkdir(cur, PRIVATE_DIR_MODE)
            os.chmod(cur, PRIVATE_DIR_MODE)
        mapio.private(cur, exact=True)
    return cur


def _write_new_private(dst_root, rel_path, data):
    parent = _ensure_private_dir(dst_root, rel_path.parts[:-1])
    flags = os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_WRONLY
    with (
        mapio.directory(parent) as dir_fd,
        os.fdopen(os.open(rel_path.name, flags, PRIVATE_FILE_MODE, dir_fd=dir_fd), "wb") as out,
    ):
        out.write(data)
    target = parent / rel_path.name
    mapio.private(target, folder=False, exact=True)
    return target


def _prepare_dirs(src, dst):
    require(not src.is_symlink() and ".." not in src.parts, "source must be a real directory")
    src_real = src.resolve(strict=True)
    require(src_real.is_dir(), "source must be a real directory")
    require(not dst.is_symlink() and ".." not in dst.parts, "destination must not be a symlink or contain '..'")
    dst_abs = dst if dst.is_absolute() else (Path.cwd() / dst)
    for ancestor in reversed(dst_abs.parents):
        require(not ancestor.is_symlink(), "destination ancestor must not be a symlink")
    dst_real = dst_abs.resolve()
    require(
        dst_real != src_real and not dst_real.is_relative_to(src_real) and not src_real.is_relative_to(dst_real),
        "destination must be separate from source directory",
    )
    if dst_real.exists():
        mapio.private(dst_real, exact=True)
    else:
        missing = []
        probe = dst_real
        while not probe.exists():
            require(not probe.is_symlink(), "destination ancestor must not be a symlink")
            missing.append(probe)
            probe = probe.parent
        for folder in reversed(missing):
            os.mkdir(folder, PRIVATE_DIR_MODE)
            os.chmod(folder, PRIVATE_DIR_MODE)
        mapio.private(dst_real, exact=True)
    return src_real, dst_real


def pack_directory(src_dir, dst_dir, *, copy_siblings=False, compact_empty_grid=True):
    """Pack every text SOB under src_dir into a separate dst_dir, verifying every file on readback."""
    src_real, dst_real = _prepare_dirs(Path(src_dir), Path(dst_dir))
    t0 = time.monotonic()
    records = []
    sob_paths = sorted(
        p
        for p in src_real.rglob("*")
        if p.is_file()
        and not p.is_symlink()
        and p.suffix.lower() == ".sob"
        and p.resolve(strict=True).is_relative_to(src_real)
    )
    require(len(sob_paths) > 0, "no .sob files found in source directory")
    for src_path in sob_paths:
        rel = src_path.relative_to(src_real)
        raw = src_path.read_bytes()
        f_t0 = time.monotonic()
        packed = pack_sob(raw, compact_empty_grid=compact_empty_grid, verify=False)
        proof = verify_sob(raw, packed)
        elapsed = time.monotonic() - f_t0
        dst_path = _write_new_private(dst_real, rel, packed)
        require(dst_path.read_bytes() == packed, f"disk readback mismatch for {rel}")
        records.append(
            {
                "path": rel.as_posix(),
                "raw_sha256": identity(raw)["sha256"],
                "packed_sha256": identity(packed)["sha256"],
                **proof,
                "seconds": round(elapsed, 4),
            }
        )
    copied = 0
    if copy_siblings:
        for path in sorted(src_real.rglob("*")):
            if (
                not path.is_file()
                or path.is_symlink()
                or path.suffix.lower() == ".sob"
                or not path.resolve(strict=True).is_relative_to(src_real)
            ):
                continue
            if path.name.lower().endswith(SIBLING_SUFFIXES_LOWER):
                _write_new_private(dst_real, path.relative_to(src_real), path.read_bytes())
                copied += 1
    report = {
        "files": len(records),
        "copied_siblings": copied,
        "xml_bytes_total": sum(r["xml_bytes"] for r in records),
        "bin_bytes_total": sum(r["bin_bytes"] for r in records),
        "seconds_total": round(time.monotonic() - t0, 3),
        "records": records,
    }
    _write_new_private(dst_real, Path("sob_pack_report.json"), (json.dumps(report, indent=2) + "\n").encode())
    return report


def main(argv=None):
    """CLI entry point to batch-convert and verify text SOB files into a new directory."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", type=Path, required=True, help="Source directory containing text .sob files")
    parser.add_argument("--dst", type=Path, required=True, help="Separate output directory (never overwrites source)")
    parser.add_argument("--copy-siblings", action="store_true", help="Also copy .ted, .tga, _SHARED.cpd/gpd siblings")
    parser.add_argument(
        "--keep-grid64", action="store_true", help="Keep 64-bit empty region grid instead of stock 32-bit empty form"
    )
    args = parser.parse_args(argv)
    report = pack_directory(
        args.src,
        args.dst,
        copy_siblings=args.copy_siblings,
        compact_empty_grid=not args.keep_grid64,
    )
    summary = {k: v for k, v in report.items() if k != "records"}
    print(json.dumps(summary))


if __name__ == "__main__":
    main()
