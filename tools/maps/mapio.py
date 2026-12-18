"""Reviewed editor inputs, explicit work roots and authenticated field handoffs."""

import hashlib
import json
import os
import re
import stat
from contextlib import contextmanager
from dataclasses import dataclass
from importlib import import_module
from pathlib import Path

from tools.twwf.thermal import SECOND, Window

SECTOR_COUNT = 8
VIEW_COUNT = 4
TALL_SIZE = 1600
SHORT_HEIGHT = 1050
SCALE_LIMIT = 0.05
MIN_WIDTH = 900
PALETTE_SIZE = 8
STROKE_LEFT = 530
STROKE_TOP = 160
STROKE_BOTTOM = 1500
SEAL_LEFT = 101
SEAL_RIGHT = 413
SEAL_TOP = 369
SEAL_BOTTOM = 754
CONTROL_COLUMNS = 3
CONTROL_ROWS = 4
SEAL_WIDTH = 284
SEAL_HEIGHT = 3
PIN_FIELDS = 2
FIELD_FILES = 7
RASTER_COLS = 683
RASTER_ROWS = 838
HEIGHT_TOLERANCE = 0.02
PLACEMENT_COUNT = 30


ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "maps/editor.json"
DOCS = "prefix/pfx/drive_c/users/steamuser/Documents/Petroglyph/TheGreatWar/Custom_Maps"
DROPS = Path("/tmp/opencode")


def require(ok, message):
    """Reject unknown input rather than inferring a default from a filename."""
    if not ok:
        raise ValueError(message)


def numbers(seq, size, upper):
    """Only nonnegative integer coordinates; no bools or float truncation."""
    return len(seq) == size and all(type(v) is int and 0 <= v < upper for v in seq)


def record(size, pin):
    """Validate an expected byte count and SHA-256 pair, never a host path."""
    require(type(size) is int and 0 < size <= 100 << 20 and re.fullmatch("[0-9a-f]{64}", pin), "invalid handoff pin")


def handoffs(doc):
    """Only known overlay types; drops, views and evidence tags are single tokens."""
    entries = doc["handoffs"]
    require(entries.keys() == {"sealed", "sparse"}, "unknown input policy")
    sectors = doc["sectors"]
    require(
        len(sectors) == len(set(sectors.values())) == SECTOR_COUNT
        and all(
            re.fullmatch("[A-Z]", key) and re.fullmatch("(Allied|German)_(0[123]|Home)", value)
            for key, value in sectors.items()
        ),
        "territory labels",
    )
    common = {"field", "rows", "drop", "bytes", "sha256"}
    policies = {}
    for mode, item in entries.items():
        extra = {"edit", "companions"} if mode == "sealed" else {"height", "views"}
        require(
            item.keys() == common | extra and re.fullmatch(r"v2-w[0-9]+\.[a-z0-9_]{8}", item["drop"]),
            "bad handoff metadata",
        )
        record(item["bytes"], item["sha256"])
        field, rows = item["field"], item["rows"]
        require(
            field in doc["files"] and field not in (doc["default"], "portal") and field not in policies,
            "bad handoff field",
        )
        policies[field] = mode
        require(
            isinstance(rows, str)
            and len(rows) == len(set(rows))
            and set(rows) <= sectors.keys()
            and len(rows) in (6, 8)
            and [sectors[k] for k in rows[-2:]] == ["Allied_Home", "German_Home"],
            "bad territory rows",
        )
        key, expected = ("edit", "duplicate") if mode == "sealed" else ("height", "sparse")
        step = item[key]
        require(
            re.fullmatch("[a-z]+", step) and doc["recipes"].get(field + "/" + step, {}).get("mode") == expected,
            "wrong handoff recipe",
        )
    require(entries["sealed"]["drop"] != entries["sparse"]["drop"], "shared drop")
    companions = entries["sealed"]["companions"]
    require(companions.keys() == {"cpd", "gpd"}, "bad companions")
    for size, pin in companions.values():
        record(size, pin)
    views = entries["sparse"]["views"]
    require(len(views) == len(set(views)) == VIEW_COUNT and all(re.fullmatch("[a-z]+", v) for v in views), "bad views")
    return policies


def configuration(doc):
    """Validate the calibrated Xvfb layout and finite bind policies before use."""
    width, short, tall = doc["display"]
    require(
        numbers(doc["display"], 3, 4097) and short < tall and width == tall == TALL_SIZE and short == SHORT_HEIGHT,
        "uncalibrated display",
    )
    require(numbers(doc["world"], 2, 100000) and doc["world"] == [27320, 33520], "world dimensions")
    for name, shape in [("movement", (312, 385)), ("territory", (306, 377))]:
        left, t, r, b = doc[name]
        require(numbers(doc[name], 4, width) and (r - left, b - t) == shape, "panel")
    x, y, k = doc["camera"]
    require(
        numbers([x, y], 2, width)
        and 0 < k < SCALE_LIMIT
        and numbers(doc["widths"], 3, width)
        and min(doc["widths"]) > MIN_WIDTH,
        "camera",
    )
    palette = doc["palette"]
    require(
        all(numbers(c, 3, 256) for c in palette) and len(set(map(tuple, palette))) == len(palette) == PALETTE_SIZE,
        "bad territory palette",
    )
    for name in ("seam", "rectangle"):
        left, t, r, b = doc[name]
        require(
            numbers(doc[name], 4, width) and STROKE_LEFT < left < r and STROKE_TOP < t < b < STROKE_BOTTOM,
            "unsafe stroke",
        )
    controls = doc["controls"]
    left, t, r, b = controls["seal"]
    require(
        numbers(controls["seal"], 4, width)
        and SEAL_LEFT <= left < r <= SEAL_RIGHT
        and SEAL_TOP <= t < b <= SEAL_BOTTOM
        and numbers(controls["columns"], 3, width)
        and len(set(controls["columns"])) == CONTROL_COLUMNS
        and len(controls["rows"]) == CONTROL_ROWS
        and all(numbers([i], 1, tall) and c in ("b", "g", "m") for i, c in controls["rows"]),
        "bad controls",
    )
    require(
        r - left == SEAL_WIDTH
        and b - t == SEAL_HEIGHT
        and len({y for y, c in controls["rows"]}) == CONTROL_ROWS
        and [c for y, c in controls["rows"]] == ["g", "b", "g", "m"],
        "incomplete seal controls",
    )
    files = doc["files"]
    require(
        len(set(files.values())) == len(files)
        and all(re.fullmatch("[a-z]+", key) and re.fullmatch("V2_[A-Z0-9_]+", stem) for key, stem in files.items()),
        "map stems",
    )
    default = doc["default"]
    recipes = doc["recipes"]
    require(
        "portal" in files
        and doc["ground"] in files
        and doc["ground"] != "portal"
        and doc["route"] in files
        and doc["route"] != "portal"
        and default in files
        and default != "portal"
        and default + "/init" in recipes
        and doc["tint"] in recipes,
        "unknown default recipes",
    )
    policies = handoffs(doc)
    allowed = {
        None: {"portal", "field", "crossing", "inspection", "visual", "pocket", "forest", "init", "sample", "relief"},
        "sealed": {"sealed", "duplicate"},
        "sparse": {"sparse", "author"},
    }
    for name, row in recipes.items():
        require(re.fullmatch("[a-z]+/[a-z]+", name), "recipe name")
        field, step = name.split("/")
        mode = row["mode"]
        require(
            field in files
            and field != "portal"
            and mode in allowed[policies.get(field)]
            and (mode == "relief") == (field == "elevation") == (name == "elevation/save")
            and (mode == "sample") == (field == "sample") == (name in ("sample/marker", "sample/shared"))
            and (mode == "init") == (step == "init") == (name == default + "/init"),
            "unknown bind policy",
        )
        require(
            set(row) <= {"mode", "sha256", "visual", "source", "terrain", "paint", "layer", "steps"}
            and ("visual" not in row or (mode == "crossing" and row["visual"] in ("object", "terrain")))
            and ("source" in row) == (mode == "portal")
            and row.get("source", "") in ("", "BASE", "SHARED"),
            "incorrect recipe options",
        )
        require(
            ("paint" in row) == ("terrain" in row) == (name == doc["tint"])
            and ("paint" not in row or mode == "visual"),
            "unverified tint",
        )
        if "steps" in row:
            target = row["steps"]
            require(
                mode == "sparse"
                and "layer" in row
                and isinstance(target, str)
                and re.fullmatch("[a-z]+", target)
                and target != doc["handoffs"]["sparse"]["height"]
                and recipes.get(field + "/" + target) == {"mode": mode, "sha256": row["sha256"]},
                "expected matching unlayered sparse steps",
            )
        if "layer" in row:
            layer = row["layer"]
            require(
                mode in ("sparse", "author")
                and isinstance(layer, dict)
                and layer.keys() == {"run", "cpd", "gpd"}
                and isinstance(layer["run"], str)
                and re.fullmatch("[a-z][a-z0-9]*", layer["run"])
                and step != doc["handoffs"]["sparse"]["height"],
                "bad layer source",
            )
            for ext in ("cpd", "gpd"):
                pair = layer[ext]
                require(
                    isinstance(pair, list) and len(pair) == PIN_FIELDS and isinstance(pair[1], str), "bad layer pin"
                )
                record(*pair)
        for key in ("sha256", "terrain", "paint"):
            if key == "sha256" or key in row:
                require(re.fullmatch("[0-9a-f]{64}", row[key]), "missing recipe pin")
    return doc


require(CONFIG.resolve() == CONFIG and CONFIG.is_file(), "nonlocal editor configuration")
MODEL = configuration(json.loads(CONFIG.read_text()))
SPARSE = MODEL["handoffs"]["sparse"]
SEALED = MODEL["handoffs"]["sealed"]
POLICIES = {row["field"]: mode for mode, row in MODEL["handoffs"].items()}
STEM = MODEL["files"][SPARSE["field"]]
DROP, PIN = DROPS / SPARSE["drop"], SPARSE["sha256"]
WAIST_PIN = SEALED["sha256"]
COMPANIONS = {
    MODEL["files"][SEALED["field"]] + "_SHARED." + ext: tuple(pair) for ext, pair in SEALED["companions"].items()
}
SECTORS = MODEL["sectors"]
ROWS = {MODEL["files"][item["field"]]: item["rows"] for item in MODEL["handoffs"].values()}


def digest(path):
    """SHA-256 of an already authorized, ordinary local file."""
    return hashlib.sha256(path.read_bytes()).hexdigest()


def recipe_path(field, step):
    """Historical evidence can reference inactive steps; never execute by path."""
    require(field in MODEL["files"] and re.fullmatch("[a-z]+", step), "bad recipe path")
    step = MODEL["recipes"].get(field + "/" + step, {}).get("steps", step)
    path = ROOT / "maps" / field / "editor" / (step + ".steps")
    require(path.resolve() == path and path.is_file(), "nonlocal recipe")
    return path


@dataclass(frozen=True)
class Job:
    """Reviewed script plus its resource policy, never arbitrary command text."""

    field: str
    mode: str
    steps: str
    options: dict
    version: str | None

    @property
    def policy(self):
        """Select the required authenticated handoff, if any."""
        return POLICIES.get(self.field)

    @property
    def lead(self):
        """Use the independent crossing prefix for lead overlays."""
        return self.mode in ("crossing", "visual", "forest", "pocket")

    @property
    def readonly(self):
        """Require a read-only map mount, in addition to read-only Data."""
        return self.mode in ("sealed", "sparse", "forest", "pocket", "sample") or self.version == "visual"


def read_only(recipe, text=None):
    """Preserve historical checks, allowing for one-CPU menu latency."""
    # Title changes before a newly loaded TED is actually painted. Menus may
    # still be unresponsive; also require a real modal before typing the SOB.
    field = recipe.parent.parent.name
    timing = MODEL["recipes"].get(field + "/" + recipe.stem, {}).get("visual")
    if not timing or recipe != recipe_path(field, recipe.stem):
        raise ValueError("not a read-only check")
    text = recipe.read_text() if text is None else text
    original = (
        f"wait 7\nexpect terrain {MODEL['files'][field]}.ted - <no server object file>\n"
        "click 22 37\nwait 1\nclick 111 156\nwait 2\nexpect object Open\n"
    )
    if text.count(original) != 1:
        raise ValueError("unknown object menu sequence")
    if timing == "terrain":
        text = text.replace("wait 9\nclick 22 37", "wait 17\nclick 22 37", 1).replace(
            "click 83 83", "dialog 83 83 Open", 1
        )
    return text.replace(
        original, original.replace("wait 7", "wait 16").replace("wait 1\nclick 111 156", "wait 2\ndialog 111 156 Open")
    )


def recipe(name, version=None):
    """Resolve only named, pinned recipes. Keep the documented editor launch alias."""
    legacy = re.fullmatch(r"tools/editor/([a-z]+)\.steps", name)
    if legacy:
        name = MODEL["default"] + "/" + legacy[1]
    field = name.split("/")[0]
    if field in POLICIES and name == field + "/init":
        name = MODEL["default"] + "/init"
    require(name in MODEL["recipes"], "unknown editor recipe")
    owner, step = name.split("/")
    row = MODEL["recipes"][name]
    mode = row["mode"]
    require((version == "shared") == (name == "sample/shared"), "incorrect overlay")
    require(
        (version is None and mode != "inspection")
        or (version == "sealed" and mode == "sealed")
        or (version in ("combined", "shared") and mode == "sample")
        or (version == "visual" and (row.get("visual") or mode == "inspection")),
        "incorrect overlay",
    )
    path = recipe_path(owner, step)
    raw = path.read_bytes()
    require(hashlib.sha256(raw).hexdigest() == row["sha256"], "recipe drift")
    text = raw.decode("ascii")
    require(("harvest" in text.lower()) == ("paint" in row), "unverified paint input")
    if version == "visual" and row.get("visual"):
        text = read_only(path, text)
    if version == "visual":
        mode = "visual"
    return Job(field, mode, text, row, version)


def selections(job, names):
    """Require the TED, all native sidecars and fresh Save As targets (case-insensitive)."""
    files = {name.casefold() for name in names}
    require(len(files) == len(names), "ambiguous file names")

    def layer(stem):
        """Require a complete native layer."""
        require(all(stem + "." + ext in files for ext in ("sob", "gpd", "cpd")), "missing input layer")

    portal = MODEL["files"]["portal"].lower()
    if job.mode in ("portal", "field"):
        source = job.options.get("source", "SHARED")
        if not source:
            require(not any(p.startswith(portal) for p in files), "keep previous map safe")
            return
        require(portal + ".ted" in files, "missing portal")
        layer(portal + "_" + source.lower())
        if source == "BASE":
            require(not any(p.startswith(portal + "_shared") for p in files), "already generated")
        if job.mode == "portal":
            return
    stem = MODEL["files"][job.field].lower()
    require(stem + ".ted" in files, "missing field")
    for line in job.steps.lower().splitlines():
        if line.startswith("type v2_"):
            target = line[5:]
            if target == stem + ".ted":
                continue
            require(target.startswith(stem + "_"), "foreign map")
            if target.endswith(".sob"):
                layer(target[:-4])
            else:
                require(not any(p.startswith(target + ".") for p in files), "keep previous layer")


def private(path, folder=True, *, exact=False):
    """Require a local, owned, non-shared directory or an independent file."""
    require(path.is_absolute() and ".." not in path.parts, path)
    for parent in reversed(path.parents):
        require(stat.S_ISDIR(parent.lstat().st_mode), path)
    s = path.lstat()
    kind = stat.S_ISDIR(s.st_mode) if folder else stat.S_ISREG(s.st_mode) and s.st_nlink == 1
    require(kind and s.st_uid == os.getuid() and not s.st_mode & 0o077 and path.resolve() == path, path)
    if exact:
        require(stat.S_IMODE(s.st_mode) == (0o700 if folder else 0o600), path)


def verify_file(path, size, expected, *, exact=False):
    """Verify the file type and mode before hashing."""
    private(path, False, exact=exact)
    require(path.stat().st_size == size and digest(path) == expected, path)


def manifest(base, size, pin, targets=None, *, exact=False):
    """Shared W19/W20 handoff; authenticate the entire tree including views."""
    private(base, exact=exact)
    m = base / "manifest.json"
    verify_file(m, size, pin, exact=exact)
    rows = json.loads(m.read_bytes())
    require(isinstance(rows, list) and all(set(r) == {"target", "bytes", "sha256"} for r in rows), "records")
    names = {r["target"] for r in rows}
    require(len(names) == len(rows) and (targets is None or names == targets), "unexpected targets")
    expected = {m}
    for row in rows:
        rel = Path(row["target"])
        require(
            rel.parts and not rel.is_absolute() and ".." not in rel.parts and rel.as_posix() == row["target"],
            "invalid target",
        )
        p = base
        for part in rel.parts[:-1]:
            p /= part
            private(p, exact=exact)
            expected.add(p)
        verify_file(base / rel, row["bytes"], row["sha256"], exact=exact)
        expected.add(base / rel)
    require(set(base.rglob("*")) == expected, "unexpected handoff")
    return rows


def asset(name):
    """Return the install path for one native map layer, never an arbitrary relative path."""
    require(re.fullmatch(r"[A-Za-z0-9_]+\.(ted|sob|gpd|cpd)", name), "bad layer name")
    folders = {".ted": "", ".cpd": "Passability/", ".gpd": "Passability/", ".sob": "ServerObjects/"}
    return "Data/Art/Maps/" + folders[Path(name).suffix] + name


def targets(stem):
    """Eight native files required for the two approved two-layer fields."""
    if stem not in ROWS:
        raise ValueError("unreviewed stem")
    return {f"Data/Art/Maps/{stem}.ted", f"Data/Art/Textures/SRGB/{stem}.tga"} | {
        f"Data/Art/Maps/{folder}/{stem}_{layer}.{ext}"
        for ext, folder in [("sob", "ServerObjects"), ("cpd", "Passability"), ("gpd", "Passability")]
        for layer in ["ALLIED_CTRL", "SHARED"]
    }


def _unique_element(parent, selector):
    return import_module("tools.twwf.validation").one(parent, selector)


def _chunk(parent, name, code):
    node = _unique_element(parent, f'Chunk[@Name="{name}"]')
    require(
        node.get("Id") == str(code) and _unique_element(parent, f'Chunk[@Id="{code}"]') is node, f"wrong id for {name}"
    )
    return node


def _grid_header(root, grid, cell):
    expected = (
        ("WIDTH", "Int32", str(RASTER_COLS)),
        ("HEIGHT", "Int32", str(RASTER_ROWS)),
        ("CELLSIZE", "Float", f"{cell:.6f}"),
    )
    for code, (key, kind, value) in enumerate(expected):
        name = f"TERRAIN_REGION_{key}_MC"
        entry = _unique_element(root, f'.//MicroChunk[@Name="{name}"]')
        require(entry in grid and entry.get("Id") == str(code) and len(entry) == 1, f"wrong header for {name}")
        require(entry[0].tag == kind and not len(entry[0]) and entry[0].text == value, f"wrong value for {name}")
    require(len(grid) == len(expected), "unexpected grid entry")


def _declarations(root, rows, stem):
    territory_rows(stem, root)
    require(len(rows) == len(ROWS[stem]), "incomplete territory list")
    for row in rows:
        require(
            row.tag == "Chunk" and row.get("Name") == "TERRAIN_REGION_INSTANCE_CHUNK" and row.get("Id") == "8032015",
            "unexpected territory row",
        )
        name = _chunk(row, "TERRAIN_REGION_INSTANCE_NAME", 8032112)
        variables = _chunk(row, "TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK", 8032111)
        slot = _unique_element(variables, 'MicroChunk[@Id="0"]')
        require(
            slot.get("Name") == "TERRAIN_REGION_INSTANCE_BITINDEX_MC"
            and len(slot) == len(name) == 1
            and not len(slot[0])
            and not len(name[0]),
            "unexpected territory declaration",
        )


def territory_payload(root, stem, cell):
    """Validate the entire editor territory layer before exposing its sole Raw element."""
    scalar = import_module("tools.maps.skirmish").scalar
    require(root.tag == "ChunkFile", "expected editor XML")
    name = scalar(root, "SOB_INSTANCE_DATA_SOB_NAME_MICROCHUNK")
    require(
        name
        and re.fullmatch(r"[A-Za-z0-9_]+_SHARED\.sob", name)
        and scalar(root, "GameModeClass::MAP_AI_PLAYER_LIST_ENTRY_MICROCHUNK") == "ENVIRONMENTPLAYER",
        "expected SHARED layer",
    )
    for key, size in (("WIDTH", RASTER_COLS), ("HEIGHT", RASTER_ROWS)):
        require(scalar(root, f"GameModeClass::MAP_{key}_CHUNK") == f"{size * cell:.6f}", "world size changed")

    group = _chunk(root, "6000", 6000)
    main = _chunk(group, "TERRAIN_REGION_MAIN_CHUNK", 8032011)
    grid = _chunk(main, "TERRAIN_REGION_VARS_CHUNK", 8032012)
    data = _chunk(main, "TERRAIN_REGION_BITS_DATA_64_CHUNK", 8032016)
    rows = _chunk(main, "TERRAIN_REGION_INSTANCE_LIST_CHUNK", 8032014)
    require(list(group) == [main] and list(main) == [grid, data, rows], "unexpected territory layout")
    for node in (group, main, grid, data, rows):
        require(
            _unique_element(root, f'.//*[@Id="{node.get("Id")}"]') is node
            and _unique_element(root, f'.//*[@Name="{node.get("Name")}"]') is node,
            "ambiguous terrain chunk",
        )
    _grid_header(root, grid, cell)
    _declarations(root, rows, stem)
    raw = _unique_element(data, "Raw")
    require(
        len(data) == 1
        and not len(raw)
        and not raw.attrib
        and not (data.text or "").strip()
        and not (raw.tail or "").strip(),
        "expected one plain Raw payload",
    )
    return raw


def territory_rows(stem, root):
    """Check every saved swatch and bit index, including unused rows."""
    require(stem in ROWS, "unknown territory list")
    expected = ROWS[stem]
    entries = root.findall('.//Chunk[@Name="TERRAIN_REGION_INSTANCE_CHUNK"]')
    labels = 'Chunk[@Name="TERRAIN_REGION_INSTANCE_NAME"]'
    bits = 'MicroChunk[@Name="TERRAIN_REGION_INSTANCE_BITINDEX_MC"]'
    require(
        len(entries) == len(root.findall(".//" + labels)) == len(root.findall(".//" + bits)) == len(expected),
        "wrong territory count",
    )
    for i, (key, row) in enumerate(zip(expected, entries, strict=False), 20):
        names = row.findall(labels + "/*")
        slots = row.findall('Chunk[@Name="TERRAIN_REGION_INSTANCE_VARIABLES_CHUNK"]/' + bits + "/*")
        require(
            len(names) == len(slots) == 1
            and names[0].tag == "String"
            and slots[0].tag == "Int32"
            and names[0].text == "Capturable_Region_" + SECTORS[key]
            and slots[0].text == str(i),
            f"unexpected territory {key} at index {i}",
        )


# Native parsers, host staging and image verification are not driver dependencies.
def inspect(stem, files):
    """Read actual editor object lists, not a generated JSON reconstruction."""
    skirmish = import_module("tools.maps.skirmish")

    def pair(layer):
        """Parse an authenticated layer by its exact native relative path."""
        key = f"Data/Art/Maps/ServerObjects/{stem}_{layer}.sob"
        return skirmish.parse_sob(Path(key), files[key])

    shared = pair("SHARED")
    territory_rows(stem, shared[0])
    return skirmish.inspect(stem, pair("ALLIED_CTRL"), shared)


def checkpoint(folder, archive=None):
    """Authenticate W20's eight SHARED field files and four evidence views."""
    files = targets(STEM)
    views = {name + ".png" for name in SPARSE["views"]}
    rows = manifest(folder, SPARSE["bytes"], PIN, files | views, exact=True)
    if archive is not None:
        archive.mkdir(mode=0o700)
        for name in ["manifest.json", *(r["target"] for r in rows)]:
            copy(folder / name, archive / name, root=archive)
    return {
        folder / r["target"]: r["sha256"] for r in rows if r["target"] in files and not r["target"].endswith(".tga")
    }


def sparse(work, create=False):
    """Stage a new independent copy only, or reverify a prior W20 overlay."""
    private(work, exact=True)
    root = work / "checkpoint"
    folder = work / "sparse"
    if create:
        checkpoint(DROP, archive=root)
    paths = checkpoint(root)
    if create:
        folder.mkdir(mode=0o700)
        for p in paths:
            copy(p, folder / p.name)
    private(folder, exact=True)
    require(set(folder.iterdir()) == {folder / p.name for p in paths}, "unexpected overlay contents")
    for p, h in paths.items():
        verify_file(folder / p.name, p.stat().st_size, h, exact=True)
    return "".join(f"{h}  {p.name}\n" for p, h in sorted(paths.items()))


def waist_manifest(base):
    """Authenticate the full W19 field and control images."""
    return manifest(base, SEALED["bytes"], WAIST_PIN)


def waist_field(work, maps):
    """Check field and preview against the original W19 handoff."""
    preview = work / "inputs"
    private(work)
    private(maps)
    private(preview)
    names = set()
    for row in waist_manifest(work / "original"):
        target = Path(row["target"])
        if target.parts[0] != "Data":
            continue
        if target.suffix == ".tga":
            p = preview / target.name
        else:
            names.add(target.name)
            p = maps / target.name
        verify_file(p, row["bytes"], row["sha256"])
    require(len(names) == FIELD_FILES and names == {p.name for p in maps.iterdir()}, "wrong field directory")


@contextmanager
def directory(path):
    """Open the absolute path one component at a time, refusing links even in ancestors."""
    raw = os.fspath(path)
    require(
        raw.startswith("/") and all(part not in ("", ".", "..") for part in raw.split("/")[1:]),
        "use a canonical absolute directory, no aliases",
    )
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open("/", flags)
    try:
        for part in Path(raw).parts[1:]:
            child = os.open(part, flags, dir_fd=fd)
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def copy(source, destination, *, root=None):
    """Create an independent file below a trusted private parent, without following links."""
    private(source, False)
    base = root if root is not None else destination.parent
    private(base)
    inner = destination.parent.relative_to(base)
    require(".." not in inner.parts and destination.name not in ("", ".."), "invalid copy target")
    for part in inner.parts:
        base /= part
        base.mkdir(mode=0o700, exist_ok=True)
        private(base)
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW
    with (
        directory(base) as dest,
        directory(source.parent) as src,
        os.fdopen(os.open(source.name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=src), "rb") as inp,
    ):
        require(os.path.samestat(os.fstat(inp.fileno()), source.lstat()), "changed copy source")
        with os.fdopen(os.open(destination.name, flags, 0o600, dir_fd=dest), "wb") as out:
            out.write(inp.read())


def sealed(work, create=False):
    """Pin only the reviewed pair of changed W19 companions."""
    waist_field(work, work / "field")
    src = work / "runs" / SEALED["edit"] / "copy"
    dest = work / "sealed"
    private(src)
    if create:
        dest.mkdir(mode=0o700)
    private(dest)
    for p in (work / "field").iterdir():
        record = COMPANIONS.get(p.name) or (p.stat().st_size, digest(p))
        verify_file(src / p.name, *record)
        if create:
            copy(src / p.name, dest / p.name)
        verify_file(dest / p.name, *record)
    require({p.name for p in dest.iterdir()} == {p.name for p in (work / "field").iterdir()}, "unexpected copy")
    return dest


def display(steps):
    """Physical Xvfb size, also required of all raw screenshots."""
    width, short, tall = MODEL["display"]
    return width, tall if steps.startswith("tall\n") else short


def temperatures(lines):
    """Reject an absent, malformed or unsafe sample in the editor console trace."""

    samples = []
    window = Window()
    for line in lines:
        if line.split(maxsplit=1)[:1] == ["Tctl"]:
            sample = re.fullmatch(r"Tctl ([0-9]+)(?:\.([0-9]{1,9}))? ([0-9]+)", line)
            require(sample, "invalid Tctl sample")
            stamp = int(sample[1]) * SECOND + int((sample[2] or "").ljust(9, "0"))
            samples.append(int(sample[3]))
            require(window.accept(stamp, samples[-1]), "unsafe Tctl")
    require(samples, "unsafe Tctl")
    return samples


def _title(step, op, args, view):
    if op == "expect":
        return " ".join(args[1:])
    require(view, "snapshot before terrain")
    if step == "tint" and args[0] in ("painted", "menu"):
        return f"{STEM}.ted* - <no server object file>"
    return view


def evidence(work, tag, step=None):
    """Reconcile a sparse or authored run against its exact steps, views and inputs."""
    pil_image = import_module("PIL.Image")

    def local(path, folder=False):
        """Check strict W20 ownership and permissions."""
        private(path, folder, exact=True)

    private(work, exact=True)
    require(re.fullmatch("[a-zA-Z0-9_-]+", tag), "bad tag")
    run = work / "runs" / tag
    local(run, True)
    job = recipe(SPARSE["field"] + "/" + (step or SPARSE["height"]))
    require(job.mode in ("sparse", "author"), "unexpected run")
    steps = job.steps
    before = sparse(work)
    copied = job.mode == "author" or "layer" in job.options
    if copied:
        require((run / "copy").is_dir(), "missing run copy")
        local(run / "copy", True)
    if "layer" in job.options:
        before = layer_listing(work, job, run)
    for name in ("overlay", "complete", "steps", "console"):
        local(run / name)
    require(
        (run / "overlay").read_text() == "sparse\n" + before and (run / "complete").read_text() == before,
        "unconfirmed overlay",
    )
    require((run / "steps").read_text() == steps, "recipe mismatch")
    lines = (run / "console").read_text(errors="replace").splitlines()
    require(
        (not job.readonly or "read-only Data and Custom_Maps, cpu0 nice19 lp1" in lines)
        and "closing private session None" in lines,
        "incomplete session",
    )
    temps = temperatures(lines)
    commands = [line.split(" ", 1) for line in lines if re.match(r"^\d+\.\d+ ", line)]
    require([line for t, line in commands] == steps.splitlines(), "driver trace mismatch")
    screen = display(steps)
    view = None
    for _, line in commands:
        op, *a = line.split()
        if op not in ("snap", "expect"):
            continue
        image = run / (a[0] + ".png")
        tree = image.with_suffix(".txt")
        local(image)
        local(tree)
        title = _title(step, op, a, view)
        if title.startswith(f"{STEM}.ted - "):
            view = title
        require(
            '"' + title + ('"' if title in ("Open", "Save As") else ' Build: 0.204.822194 - DX11 - TerrainEditor"')
            in tree.read_text(),
            "window " + a[0],
        )
        with pil_image.open(image) as im:
            require(im.size == screen and im.mode == "RGB" and im.format == "PNG", "wrong display")
            im.verify()
    for p in run.iterdir():
        if not (copied and p.name == "copy"):
            local(p)
    return run, dict(
        seconds=float(commands[-1][0]),
        start_mC=temps[0],
        peak_mC=max(temps),
        samples=len(temps),
        manifest=PIN,
        hashes={p.name: digest(p) for p in sorted(run.iterdir()) if p.is_file()},
    )


def heights(work, raster, design):
    """Check each saved anchor, attachment and height versus design and export."""
    parse_sob = import_module("tools.maps.skirmish").parse_sob

    ground, actual, pixel, errors = raster
    files = {str(p.relative_to(work / "checkpoint")): p.read_bytes() for p in (work / "checkpoint/Data").rglob("*.sob")}
    report = inspect(STEM, files)
    require(not report["review"], "role review required")
    anchors = {r["role"]: r["xy"] for r in design.values() if r["role"] != "survey anchor only; do not place"}
    table = []
    for name, data in sorted(files.items()):
        rows = parse_sob(Path(name), data)[1]["objects"]
        require(len(rows) == (20 if name.endswith("_SHARED.sob") else 10), "object count")
        by_id = {row["id"]: row for row in rows}
        for row in rows:
            x, y, z = row["xyz"]
            if row["type"] != "SPAWNER":
                require((x, y) == tuple(anchors.pop(row["name"])), "anchor moved " + row["name"])
                if row["parent"]:
                    require(by_id[row["parent"]]["xyz"][:2] == [x + 75, y + 75], "flag drift")
            c, r = pixel(x, y)
            require(0 <= c < RASTER_COLS and 0 <= r < RASTER_ROWS, "off grid")
            dz = float(abs(z - ground[r, c]))
            require(dz < HEIGHT_TOLERANCE, "saved height drift " + row["name"])
            table.append(
                dict(
                    id=row["id"],
                    name=row["name"],
                    xyz=row["xyz"],
                    pixel=[c, r],
                    object_error=dz,
                    export_error=float(abs(z - actual[r, c])),
                )
            )
    require(not anchors and len(table) == PLACEMENT_COUNT, "incomplete placements")
    return dict(
        pixel_count=ground.size,
        byte_mae=errors[0],
        byte_max=errors[1],
        object_max=max(row["object_error"] for row in table),
        export_object_max=max(row["export_error"] for row in table),
        objects=table,
    )


def bank(work, tag, transfer, design):
    """Bank verified W20 evidence once, never replace the original export."""
    run, record = evidence(work, tag)
    source = run / "out.png"
    private(source, False, exact=True)
    raw = source.read_bytes()
    record.update(heights(work, transfer(STEM, raw), design))
    record.update(run=str(run), bytes=len(raw))
    out = work / "height"
    out.mkdir(mode=0o700)
    saved = out / "out.png"
    copy(source, saved)
    require(digest(saved) == record["hashes"]["out.png"], "copy changed")
    proof = out / "proof.json"
    with os.fdopen(os.open(proof, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as out_file:
        json.dump(record, out_file, indent=2)
        out_file.write("\n")
    for p in (saved, proof):
        private(p, False, exact=True)
        p.chmod(0o400)
        print(p, p.stat().st_size, digest(p))
    out.chmod(0o500)
    print({k: v for k, v in record.items() if k not in ("objects", "hashes")})


def layer_records(work, layer):
    """Only the two reviewed SHARED companions may differ from authenticated sparse."""
    records = {p.name: (p.stat().st_size, digest(p)) for p in (work / "sparse").iterdir()}
    if layer:
        for ext in ("cpd", "gpd"):
            records[STEM + "_SHARED." + ext] = layer[ext]
    return records


def layer_source(work, layer):
    """Locate an independently saved editor output without exposing its directory."""
    if not layer:
        return work / "sparse"
    source = work / "runs" / layer["run"] / "copy"
    private(source.parent, exact=True)
    private(source, exact=True)
    return source


def authored(work, layer, dest):
    """Make a new copy from pinned inputs. Never mount a previous save for writing."""
    source = layer_source(work, layer)
    dest.mkdir(mode=0o700)
    for name, expected in layer_records(work, layer).items():
        verify_file(source / name, *expected, exact=True)
        copy(source / name, dest / name)
        verify_file(dest / name, *expected, exact=True)
    return dest


def layer_listing(work, job, run):
    """Recheck the immutable source of an edit, or the read-only copy of a reopen."""
    layer = job.options["layer"]
    folder = run / "copy" if job.readonly else layer_source(work, layer)
    private(folder, exact=True)
    listing = []
    for name, pin in sorted(layer_records(work, layer).items()):
        verify_file(folder / name, *pin, exact=True)
        listing.append(f"{pin[1]}  {name}\n")
    if job.readonly:
        require(len(list(folder.iterdir())) == len(listing), "unexpected layer file")
    return "".join(listing)


def overlay(work, job, run):
    """Select authenticated readbacks or independent writing copies, never originals."""
    mode = job.policy if job.mode == "init" else job.mode
    extra = []
    if mode in ("sparse", "author"):
        before = sparse(work)
        source = work / "sparse"
        layer = job.options.get("layer")
        if mode == "author" or layer:
            source = authored(work, layer, run / "copy")
        if layer:
            before = layer_listing(work, job, run)
        with (run / "overlay").open("x") as marker:
            marker.write("sparse\n" + before)
    elif mode == "relief":
        source = work / DOCS
        import_module("tools.maps.mapformat.relief").verify_inputs(source)
    elif mode == "sample":
        reopen = import_module("tools.maps.mapformat.reopen")
        source = reopen.directory(work, job.version)
        listing = reopen.inspect(source, job.version)
        with (run / "overlay").open("x") as marker:
            marker.write(listing)
    elif mode in ("duplicate", "sealed"):
        waist_field(work, work / "field")
        source = sealed(work) if job.version else work / "field"
        (run / "source").write_text(job.version or "field")
        if mode == "duplicate":
            dest = run / "copy"
            dest.mkdir(mode=0o700)
            for path in source.iterdir():
                copy(path, dest / path.name)
            waist_field(work, dest)
            source = dest
    elif mode in ("visual", "forest", "pocket"):
        source = work / mode
        private(source)
        (run / "overlay").write_text(mode + "\n")
        terrain = source / (MODEL["files"][job.field] + ".ted")
        private(terrain, False)
        h = digest(terrain)
        (run / "terrain.sha256").write_text(h + "\n")
        if "paint" in job.options:
            require(h == job.options["terrain"], "changed terrain")
            paint = work / "harvest/Harvest.tga"
            private(paint, False)
            require(digest(paint) == job.options["paint"], "unreviewed tint")
            (run / "paint.sha256").write_text(job.options["paint"] + "\n")
            extra = ["--ro-bind", str(paint), "/harvest/Harvest.tga"]
    else:
        source = work / DOCS
    return source, extra


def confirm(work, run, code, job=None):
    """Recheck the sparse overlay after teardown, mark only a clean return."""
    after = sparse(work)
    if job is not None and "layer" in job.options:
        after = layer_listing(work, job, run)
    private(run, exact=True)
    private(run / "overlay", False, exact=True)
    require((run / "overlay").read_text() == "sparse\n" + after, "changed overlay")
    if code == 0:
        with (run / "complete").open("x") as out:
            out.write(after)


def group(root, name):
    """Find a named XML group in the editor object tree."""
    return root.find(f'.//Chunk[@Name="{name}"]')


def prop(obj, name):
    """Read one native object property element."""
    return obj.find(f'.//MicroChunk[@Name="{name}"]/*')


def objects(root):
    """Pair original object names with their XML records."""
    for item in group(root, "140"):
        yield prop(item, "NAME_DATAPACK_MICROCHUNK").text, item


def position(item, name, xy, elevation):
    """Place an editor child/marker plus its optional spawner on the same height grid."""
    positions = item.findall('.//MicroChunk[@Name="POSITION_DATAPACK_CHUNK"]/*')
    require(len(positions) == (1 if name.startswith("MARKER_") else 2), name)
    for i, pos in enumerate(positions):
        a, b = (v + 75 * i for v in xy)
        pos.text = f"{a:.6f} {b:.6f} {elevation(a, b) + 0.01:.6f}"
    for offset in item.findall('.//MicroChunk[@Name="Z_OFFSET_DATAPACK_CHUNK"]/*'):
        offset.text = "0.010000"


def inventory(path, roles, regions, *, lattice, bounds=((-12440, -15540), (12440, 15540))):
    """Verify native anchors, factions, attachment offsets and lattice against design."""
    parse_sob = import_module("tools.maps.editor").parse_sob

    root, data = parse_sob(path, path.read_bytes())
    require(
        data["size"] == MODEL["world"]
        and data["bounds"] == [list(end) for end in bounds]
        and data["region_grid"] == dict(columns=683, rows=838, cell=40),
        "unexpected frame",
    )
    require(data["regions"] == regions, "region declaration drift")
    control = not regions
    objs = {obj["id"]: obj for obj in data["objects"]}
    expected = sum(1 if name.startswith("MARKER_") else 2 for name in roles)
    require(len(objs) == expected, "wrong object count")
    by_name = {obj["name"]: obj for obj in objs.values()}
    records = dict(objects(root))
    for name, xy in roles.items():
        obj = by_name[name]
        require(obj["type"] == name[:-4] and obj["xyz"][:2] == list(xy), name)
        if name.startswith("MARKER_"):
            facing = prop(records[name], "FACING_DATAPACK_CHUNK").text
            require(list(map(float, facing.split())) == [0, 0, 45.010986], "start rotated")
            require(obj["faction"] == "HUMANPLAYER" and obj["parent"] is None and lattice(*xy), name)
        else:
            flag = objs[obj["parent"]]
            faction = "ENEMYPLAYER" if control else "ENVIRONMENTPLAYER"
            require(flag["type"] == "SPAWNER" and flag["faction"] == faction, "wrong flag")
            require(flag["xyz"][:2] == [c + 75 for c in xy], "detached flag")
    return data


def native_files(maps, inputs, title, layers):
    """Yield a terrain, complete companion sets and the original preview, in order."""
    yield maps / (title + ".ted"), "Maps"
    for layer in layers:
        for ext in ("sob", "cpd", "gpd"):
            yield maps / f"{title}_{layer}.{ext}", "Maps/" + ("ServerObjects" if ext == "sob" else "Passability")
    yield inputs / (title + ".tga"), "Textures/SRGB"


def file_records(files):
    """Index independent editor saves only; do not interpret opaque companions."""
    records = []
    for f, folder in files:
        require(f.resolve() == f and f.is_file() and f.stat().st_nlink == 1 and f.stat().st_size, str(f))
        records.append(
            dict(source=str(f), target=f"Data/Art/{folder}/{f.name}", bytes=f.stat().st_size, sha256=digest(f))
        )
    return records


def readback(work, field, tag, step, *, verify_images=False):
    """Check local evidence against its actual recipe, titles and completion marker."""
    require(re.fullmatch("[a-zA-Z0-9_-]+", tag), "bad run tag")
    run = work / "runs" / tag
    private(work)
    private(run)

    def file(name):
        """Require an independent file under this run."""
        path = run / name
        private(path, False)
        return path

    path = recipe_path(field, step)
    script = path.read_bytes()
    if (run / "overlay").exists() and MODEL["recipes"].get(field + "/" + step, {}).get("visual"):
        require(file("overlay").read_text() == "visual\n", "wrong overlay")
        script = recipe(field + "/" + step, "visual").steps.encode("ascii")
    require(file("steps").read_bytes() == script, "recipe mismatch")
    require(
        "closing private session None" in file("console").read_text(errors="replace").splitlines(), "unfinished run"
    )
    for line in script.decode("ascii").splitlines():
        if line.startswith("expect "):
            _, name, title = line.split(" ", 2)
            require(re.fullmatch("[a-zA-Z0-9_-]+", name) and title in file(name + ".txt").read_text(), line)
            if verify_images:
                pil_image = import_module("PIL.Image")

                with pil_image.open(file(name + ".png")) as screenshot:
                    require(screenshot.size == display(script.decode("ascii")), "wrong display")
                    screenshot.verify()
    return run
