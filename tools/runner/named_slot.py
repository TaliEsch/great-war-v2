"""Render a reviewed private trio offline. No writes, launch, install or ability to select a profile."""

from pathlib import Path

from tools.runner.guard_files import digest, require

SESSION = "2e7c6345ed0ce7b7042b1ffab431c8359aedac84772fc599f95e5ae410906d9e"
EXTENSION = "ba678d04b0ecd145d05a1af03f5b8c1c94f65586597bbca47f84862d32ec01b9"
FIXTURE = "2b7708dc73d3fb68a499f62e90cd710223afb0c65b3cf752feab38011381834b"


def _replace(code, old, new):
    require(code.count(old) == 1)
    return code.replace(old, new)


def _section(code, start, end, new):
    require(code.count(start) == 1)
    left = code.index(start)
    return code[:left] + new + code[code.index(end, left) :]


# No historical step selectors in this session. The public control remains separate.
OPTIONS = """  --carryover-capture|--carryover-load)
    [[ $# == 3 && $2 =~ ^P[1-9][0-9]*-[A-Z0-9][A-Z0-9-]{0,31}$ && ${#2} -le 48 ]] || exit 2
    mode=$1; name=$2; shift 2;;
"""
CHECK = """if [[ $mode == --carryover-* ]]; then
    visit=${run##*/}
    [[ ${visit%[a-z]} == "${name%%-*}" ]] || exit 2
fi
"""
STATES = '''extension=$D/.step4-active
for state in "$D/.step0-active" "$D/.step1-active" "$D/.step2-active" "$D/.step3-active" "$extension"'''


SEALED_PIN = r"""    local pin=$D/.game-zip-sha256
    [[ -f $pin && ! -L $pin && -O $pin && $(stat -c %a:%h:%s "$pin") == 400:1:65 ]] &&
        cmp -s -- "$pin" <(printf '%s\n' "$expected") || { echo 'REFUSED: seal changed'; exit 3; }
"""


# No argument can select this path. A tester loading the exact kit gets no exception.
RECEIPT = r"""    "$D/game-fixture" verify "$name" "$zip"
    if [[ $mode == --carryover-load && ( -e $used || -L $used ) ]]; then
        [[ -n $proof_pair ]] && first_pair=$(load_proof "$used") && [[ $proof_pair == "$first_pair" ]] || {
            echo 'stop reason=load-receipt need=matching got=changed'; exit 3;
        }
    elif [[ -n $proof_pair ]]; then
        echo 'stop reason=load-receipt need=consumed got=missing'; exit 3
    fi"""

PREFLIGHT = r"""load_proof() {
    local p engine=$D/.step4/pin
    for p in "$1" "$engine"; do
        [[ -f $p && ! -L $p && -O $p && $(stat -c %a:%h "$p") == 400:1 ]] || return 1
    done
    sha256sum <"$1" && sha256sum <"$engine"
}
used=$D/.game-load-used-${run##*/}
proof_pair=
if [[ $mode == --carryover-load ]]; then
    [[ ! -e $used && ! -L $used ]] || {
        echo 'stop reason=load-proof need=unused got=spent'; exit 3;
    }
    if [[ -e $D/.game-load-pin || -L $D/.game-load-pin ]]; then
        proof_pair=$(load_proof "$D/.game-load-pin") || {
            echo 'stop reason=load-proof need=sealed-pair got=invalid'; exit 3;
        }
    fi
fi
"""

READBACK = r"""if [[ -n $proof_pair ]]; then
    [[ ! -e $D/.game-load-pin && ! -L $D/.game-load-pin ]] &&
        final_pair=$(load_proof "$used") && [[ $proof_pair == "$final_pair" ]] || {
        echo 'stop reason=changed-load-proof need=unchanged got=mismatch'; exit 3;
    }
fi
"""


def session(original):
    """The reviewed session owns launch, readiness, drain, journal and restoration order."""
    require(digest(original) == SESSION)
    code = Path(__file__).with_name("game-session").read_text()
    code = _section(code, "  --load-check)", "  --capture-fixture|", OPTIONS)
    code = _section(code, "if [[ $mode == --load-check ]]; then [[", "phase=$run/", CHECK)
    code = _section(code, "extension=$D/.step0-active", ' "$flag" "$D/.real-game-mod.json"', STATES)
    code = _replace(
        code,
        r"module=[01]\ entry=",
        r"module=[01]\ bridge=[01]\ spec=[01]\ maps=[01]"
        r"\ bridge_spec=[01]\ carryover_spec=[01]\ entry=",
    )
    code = _replace(code, "$mode == --save-fixture", "$mode == --save-fixture || $mode == --carryover-load")
    code = _replace(code, "$mode == --capture-fixture", "$mode == --capture-fixture || $mode == --carryover-capture")
    code = _replace(code, "if [[ $mode == --save-fixture ||", PREFLIGHT + "if [[ $mode == --save-fixture ||")
    code = _replace(code, '    "$D/game-fixture" verify "$name" "$zip" >/dev/null', RECEIPT)
    code = _replace(
        code, 'check_operator\necho "offline admission;', READBACK + 'check_operator\necho "offline admission;'
    )
    points = 2  # arm and withdraw
    require(code.count("--load-check") == points)
    return (
        _replace(code, "    local digest\n", "    local digest\n" + SEALED_PIN)
        .replace("--load-check", "--carryover-*")
        .encode()
    )


# Identical parent grammar in both generated guards. Withdrawal must work after log or pin loss.
PARENT = r"""
def parent_call(host, run):
    require(re.fullmatch(r'P[1-9][0-9]*[a-z]?', run.name) and run.parent == host / 'play-evidence')
    parent = Path('/proc') / str(os.getppid())
    require((parent / 'exe').resolve() == Path('/usr/bin/bash'))
    args = (parent / 'cmdline').read_bytes().split(b'\0')
    require(args[1:3] == [os.fsencode(host / 'game-session'), b'--mod'] and args[3].startswith(b'/'))
    archive, flag, slot, *tail = args[3:]
    require(re.fullmatch(rb'[A-Za-z0-9][A-Za-z0-9-]{0,47}', slot))
    if flag in (b'--carryover-capture', b'--carryover-load'):
        require(re.fullmatch(rb'P[1-9][0-9]*-[A-Z0-9][A-Z0-9-]{0,31}', slot))
        require(re.fullmatch(slot.split(b'-')[0] + rb'[a-z]?', os.fsencode(run.name)))
        require(len(tail) == 2)
    else:
        require(flag in (b'--capture-fixture', b'--save-fixture'))
    require(tail == [b''] or (len(tail) == 2 and not tail[1] and re.fullmatch(rb'[1-9][0-9]?|1[01][0-9]|120',tail[0])))
    return parent, archive, flag, slot

"""

CALLER = r"""
def caller(home, run, operation, archive):
    host = home / 'Tali/AI/GreatWar'
    require(Path(__file__) == host / 'game-extension' and not Path(__file__).is_symlink())
    parent, _, flag, _ = parent_call(host, run)
    require(flag.startswith(b'--carryover-'))
    if operation != 'remove':
        require(Path(os.readlink(parent / 'fd/1')) == run / 'runner.log')
        require(regular(host / '.game-run-active', 0) == b'')
        pin = host / '.game-zip-sha256'
        require(stat.S_IMODE(pin.lstat().st_mode) == SEALED and regular(pin,65) == (archive + '\n').encode())
        if operation == 'watch':
            load_bundle(host / '.step4', run, archive, 4, STEP_CONFIG[4][1])


"""


def extension(original):
    """Keep the private bundle check, journal and withdrawal code byte-for-byte."""
    require(digest(original) == EXTENSION)
    code = _section(original.decode(), '    0: (".step0"', '    4: (".step4"', "")
    code = _section(
        code,
        '    if re.fullmatch("P104',
        "PRIVATE =",
        "    require(re.fullmatch(r'P[1-9][0-9]*[a-z]?', name))\n    return 4\n\n",
    )
    code = _section(code, "# Use the unmodified Day 6", "MAX_PATH =", "")
    code = _section(
        code,
        "    require(archive == DAILY",
        "    private(bundle)",
        '    require(step == 4 and re.fullmatch(r"[0-9a-f]{64}",archive))\n',
    )
    code = _section(
        code,
        "    # Allow up to a 30-minute",
        "    while True:",
        "    deadline = time.monotonic() + 125 * 60  # 120 minutes plus setup and drain\n",
    )
    code = _section(code, "def caller(", "def main():", PARENT + CALLER)
    return _section(
        code,
        "    if step == 4:",
        "    trial = Trial(home, run)",
        '    require(step == 4 and re.fullmatch(r"[0-9a-f]{64}",archive))\n    caller(home, run, operation, archive)\n',
    ).encode()


COMPATIBLE = r"""
LOAD = '.game-load-pin'
KIT = r'twwf-extended/work/march-[a-z0-9_]{8}/V2-TEST-campaign-march-([0-9a-f]{12})\.zip'
LUA = 'V2_TEST/Data/luaversions/current/lua/'
TACTICAL = {LUA + n + '.lua' for n in ('V2/Push', 'MapScripts/V2_FirstField', 'MapScripts/V2_MarchOrders')}


def sealed(folder, name):
    with regular(folder, name) as src:
        require(stat.S_IMODE(os.fstat(src.fileno()).st_mode) == 0o400,
                'stop reason=load-proof need=0400 got=permissions')
        raw = src.read(4097)
        require(len(raw) <= 4096, 'stop reason=load-proof need=bounded got=oversize')
        return raw


def members(stack, archive, seal):
    require(archive.is_relative_to(HOST), 'stop reason=package need=host got=outside')
    match = re.fullmatch(KIT, str(archive.relative_to(HOST)))
    require(match, 'stop reason=package need=March got=unknown')
    with regular(directory(stack, archive.parent, private=True), archive.name) as src:
        raw = src.read((96 << 20) + 1)
    require(len(raw) <= 96 << 20 and hashlib.sha256(raw).hexdigest() == seal,
            'stop reason=archive need=pinned got=mismatch')
    with zipfile.ZipFile(BytesIO(raw)) as z:
        files = z.infolist()
        # tools/twwf/march.py: 51 V2_TEST entries plus INSTALL.md, REVISION.txt and SHA256SUMS.
        require(len(files) == 54 and sum(f.file_size for f in files) <= 96 << 20,
                'stop reason=package need=bounded-54 got=wrong-size')
        require(len({f.filename.casefold() for f in files}) == len(files),
                'stop reason=package need=unique got=duplicate')
        require(all(f.external_attr == 0o100600 << 16 and f.orig_filename == f.filename for f in files),
                'stop reason=package need=regular got=unexpected-entry')
        require(re.fullmatch(match[1].encode() + rb'[a-f0-9]{28}\n', z.read('REVISION.txt')),
                'stop reason=revision need=matching got=unexpected')
        return {f.filename: hashlib.sha256(z.read(f)).digest() for f in files}


def compatibility(stack, root, run, name, archive, seal):
    raw = sealed(root, LOAD)
    pattern = f'{run} {name} {seal} ({name.split("-")[0]}[a-z]?) ({SHA}) ({SHA}) ({KIT})\n'
    match = re.fullmatch(pattern, raw.decode('ascii'))
    require(match, 'stop reason=load-pin need=current got=invalid')
    prior, old, proof, path = match.group(1, 2, 3, 4)
    require(prior < run and old != seal, 'stop reason=load-order need=earlier got=stale')
    engine = sealed(directory(stack, HOST / '.step4', private=True), 'pin')
    header, _, body = engine.partition(b'\n')
    require(header == f'{run} {seal}'.encode() and re.fullmatch(rb'([0-9a-f]{64}  [\w./-]+\n){8}', body),
            'stop reason=engine need=bound-eight got=invalid')
    require(hashlib.sha256(f'{prior} {old}\n'.encode() + body).hexdigest() == proof,
            'stop reason=engine need=unchanged got=mismatch')
    before = members(stack, HOST / path, old)
    after = members(stack, archive, seal)
    require(before.keys() == after.keys() and TACTICAL <= before.keys(),
            'stop reason=layout need=same-files got=mismatch')
    delta = sorted(n for n in after if before[n] != after[n])
    require(set(delta) <= TACTICAL | {'REVISION.txt', 'INSTALL.md', 'SHA256SUMS'},
            'stop reason=compatibility need=tactical-only got=mismatch')
    return raw, engine, old, delta


"""

ATTEST = r"""
def attest(stack, archive, manifest):
    with regular(directory(stack, manifest.parent), manifest.name) as src:
        lines = [line for line in src if b'"buildid"' in line.lower()]
        require(len(lines) == 1 and re.fullmatch(rb'\s*"buildid"\s+"17044257"\s*', lines[0]))
    require(archive.is_absolute() and '..' not in archive.parts)
    with regular(directory(stack, archive.parent, private=True), archive.name) as src:
        seal = digest(src)
    root = directory(stack, HOST)
    with regular(root, '.game-zip-sha256') as pin:
        require(stat.S_IMODE(os.fstat(pin.fileno()).st_mode) == 0o400)
        require(pin.read(66) == (seal + '\n').encode())
    result = []
    for name in ('.game-run-active', '.game-session-snapshot.ok'):
        with regular(root, name, private=True) as marker:
            st = os.fstat(marker.fileno())
            require(st.st_size == 0)
            result.append((st.st_dev, st.st_ino, st.st_ctime_ns))
    return seal, result


def caller(mode, name, archive):
    require(Path(__file__) == HOST / 'game-fixture' and not Path(__file__).is_symlink())
    log = Path(os.readlink(Path('/proc') / str(os.getppid()) / 'fd/1'))
    require(log.name == 'runner.log')
    _, path, flag, slot = parent_call(HOST, log.parent)
    require(os.fsencode(archive) == path and os.fsencode(name) == slot)
    writing = flag in (b'--carryover-capture', b'--capture-fixture')
    require(mode == ('capture' if writing else 'verify'))
    return flag, log.parent.name


def run(stack, mode, name, archive):
    os.umask(0o077)
    archive = Path(archive)
    flag, run_id = caller(mode, name, archive)
    steam = STEAM.resolve(strict=True)
    manifest = steam / MANIFEST
    initial = attest(stack, archive, manifest)
    store = directory(stack, HOST / 'play-evidence/fixtures', private=True)
    user, before = steam / PROFILE, HOST / '.game-session-snapshot'

    root = directory(stack, HOST)
    permit = None
    binding = initial[0]
    if flag == b'--carryover-load' and LOAD in names(root):
        permit = compatibility(stack, root, run_id, name, archive, binding)
        raw, engine, binding, delta = permit

    def verify():
        require(caller(mode, name, archive) == (flag, run_id))
        require(initial == attest(stack, archive, manifest))

    previous = names(saves(stack, directory(stack, before)))
    context = Snapshot(previous, ('17044257', binding), verify)
    if mode == 'capture':
        require(name.casefold() not in names(store))
        capture(stack, store, name, saves(stack, directory(stack, user)), context)
    else:
        verify_kept(stack, store, name, (user, before), context)
        if permit:
            used = '.game-load-used-' + run_id
            publish(root, LOAD, used, verify)
            require(sealed(root, used) == raw and LOAD not in names(root),
                    'stop reason=load-proof need=consumed got=mismatch')
            require(sealed(directory(stack, HOST / '.step4', private=True), 'pin') == engine,
                    'stop reason=engine need=unchanged got=changed')
            print(f'load: slot={name} old={binding} new={initial[0]} changed={",".join(delta)}', flush=True)


"""


def _roots(script):
    """Only extract defaults from the exact private base. Never use caller overrides."""

    def path(key, var):
        start = key + "=${" + var + ":-"
        (line,) = (line for line in script.splitlines() if line.startswith(start))
        require(line.endswith("}"))
        result = Path(line[len(start) : -1])
        require(result.is_absolute() and ".." not in result.parts)
        return result

    user, acf = path("U", "TWWF_GUARD_U"), path("ACF", "TWWF_ACF")
    steam = acf.parent.parent
    host = path("S", "TWWF_GUARD_S").parent
    return dict(HOST=host, STEAM=steam, PROFILE=user.relative_to(steam), MANIFEST=acf.relative_to(steam))


def fixture(original):
    """Use the current private defaults, exclusive capture and read-only kept check. Never import."""
    require(digest(original) == FIXTURE)
    code = Path(__file__).with_name("game-fixture").read_text()
    code = _section(code, "# finish_archive", "class RefusalError", "\n")
    code = _section(code, "def binding(", "def saves(", "")
    code = _section(code, "def import_save(", "def listed(", "")
    code = _replace(code, '"kept-saves.txt")', '"kept-saves.txt", private=True)')
    code = _replace(
        code,
        '    if os.environ.get("TWWF_KEEP_MANUAL") == "1":\n        require(save.endswith',
        "    require(save.endswith",
    )
    # Host and Steam parents can be group writable. Private files, fixtures and seals cannot.
    checks = 2  # directory and regular
    require(code.count("not st.st_mode & 0o022") == checks)
    code = code.replace("not st.st_mode & 0o022", "not st.st_mode & 0o002")
    paths = "".join(f"{key} = Path({str(path)!r})\n" for key, path in _roots(original.decode()).items())
    code = _section(code, "def run(", "if __name__ ==", paths + PARENT + COMPATIBLE + ATTEST)
    return _replace(code, '"import", "capture"', '"capture"').encode()
