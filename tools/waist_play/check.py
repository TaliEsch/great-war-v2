"""W22: compare one private, redacted server print extract to the pinned field.
No launcher, log discovery, writes or game verdict. See docs/tests/waist-play.md.
"""
import argparse
from hashlib import sha256
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent / 'private'
PIN = 'd090acd08ce6c3f4be19e1e01d441b513b808b9e68e2cb69d347362e3284000b'
FIELD = 'V2_WAIST_00'
PREFIX = 'TrenchTemplates.' + FIELD + '_TMP_'
PHASE = 'GAME_PHASE_TACTICAL_'
CHOICE = 'HARDCHOICE_GENERIC_USE_TRENCH_TEMPLATE_01_Choice_0'


class Incomplete(Exception):
    """Only fixed diagnostic strings, never raw evidence."""


def require(ok, reason):
    if not ok:
        raise Incomplete(reason)


def regular(path):
    require(path.resolve() == path and path.is_file() and path.stat().st_nlink == 1,
            'expected an independent regular file')
    return path.read_bytes()


def stage(root):
    manifest = regular(root / 'SHA256SUMS')
    require(sha256(manifest).hexdigest() == PIN, 'wrong W22 receipt')
    files = dict(line.split('  ')[::-1] for line in manifest.decode('ascii').splitlines())
    actual = set()
    for p in root.rglob('*'):
        require(not p.is_symlink(), 'link in input')
        if not p.is_dir():
            actual.add(str(p.relative_to(root)))
    require(len(files) == 18 and actual == set(files) | {'SHA256SUMS'}, 'wrong file set')
    layouts = {}
    for name, digest in files.items():
        data = regular(root / name)
        require(sha256(data).hexdigest() == digest, 'field bytes changed')
        if name.endswith('_PLAYER.lua'):
            rows = re.findall(r'ObjectType="(\w+)", Position=\{X=(-?\d+), Y=(-?\d+)\}, Facing=([\d.]+)',
                              data.decode('ascii'))
            require(len(rows) == 8, 'unexpected template')
            layouts[Path(name).stem] = {(t, int(x), int(y)): float(a) for t, x, y, a in rows}
    require(len(layouts) == 2 and all(len(r) == 8 for r in layouts.values()), 'layout mismatch')
    return layouts


def check_rows(lines, expected):
    # pairs() need not preserve source order. Match each position/type once,
    # its facing at log precision and its own return, not a final 8 alone.
    keys = ('ObjectType:', 'X:', 'Y:', 'Facing:', 'Object Built and have now built:')
    parts = [s for s in lines if s.startswith(keys)]
    require(len(parts) == 40, 'missing or extra row fields / returns')
    remaining = expected.copy()
    for i in range(8):
        group = parts[i*5:i*5+5]
        require(all(s.startswith(k) for s, k in zip(group, keys)), 'incomplete row sequence')
        kind, x, y, angle, count = (s.split(':', 1)[1].strip() for s in group)
        target = remaining.pop((kind, float(x), float(y)), None)
        require(target is not None and abs(float(angle) - target) <= .001 and int(count) == i+1,
                'wrong row, duplicate or nonconsecutive return')


def review(text, layouts):
    # Only line numbers and fixed vocabulary leave the private evidence area.
    lines = [' '.join(s.split()) for s in text.splitlines()]
    require(lines and not any('\x00' in s for s in lines), 'empty or wrong encoding')
    context = 'unattributed'
    for n, s in enumerate(lines, 1):
        if re.search(r'(?i)steam|\bauth', s):
            raise Incomplete('Steam/auth reference: stop for operator review')
        if re.search(r'(?i)error|unable to construct|V2_WAIST_00:\s|traceback|faction check is failing', s):
            print('fault cue at line', n)
            raise Incomplete('inspect private fault; no retry')
        if s.startswith(PHASE) and s[len(PHASE):] in ('PRE_BATTLE', 'PRE_BATTLE_EVENTS', 'BATTLE'):
            print('phase print', n, s[len(PHASE):])
        if s in ('==HUMAN PLAYER INFO==', '==AI PLAYER INFO=='):
            context = 'pre-count'
        elif s == '==ENVIRONMENTPLAYER INFO==':
            context = 'unattributed'
        elif s.startswith('==FINAL VICTORYSCORE :: '):
            context = 'settlement only'
        if re.search(r'\bCPoints(?:Owned|Max)\b', s):
            print('inspect counter line', n, '— last header:', context)

    loads = [i for i, s in enumerate(lines) if re.fullmatch(r'==.+::Loaded==', s)]
    require(len(loads) == 1 and lines[loads[0]] == f'=={FIELD}::Loaded==', 'missing, mixed or repeated map load')
    pos = loads[0]
    print('server instance print at line', pos+1)
    fields = [(side+suffix, PREFIX+side.upper()+'_000'+('_PLAYER' if suffix else ''))
              for suffix in ('', 'Player') for side in ('North', 'South')]
    bindings = [s for s in lines[pos+1:] if s.startswith('MapData.TrenchData')]
    expected = [f'MapData.TrenchData{k} is: {v}' for k, v in fields]
    require(bindings[:4] == expected, 'no ordered four-name Waist binding')
    for line in expected:
        pos = lines.index(line, pos+1)
    print('four Waist bindings through line', pos+1, '(not counted totals)')

    regions = [(f'CAPTURE_POINT_{side.upper()}_0{i}_000', f'{side}_0{i}')
               for side in ('Allied', 'German') for i in (1, 2)]
    regions += [('PLAYER_COMMAND_TRENCH', 'Allied_Home'), ('GERMAN_COMMAND_TRNCH', 'German_Home')]
    found = [(i, s) for i, s in enumerate(lines) if ' is in Region:' in s]
    require(len(found) == 6, 'need six region prints')
    indices = set()
    for (i, s), (obj, sector) in zip(found, regions):
        match = re.fullmatch(obj + ' is in Region: Capturable_Region_' + sector + r' with Index: (\d+)', s)
        require(i > pos and match, 'wrong region, order or format')
        indices.add(int(match[1]))
        pos = i
    require(len(indices) == 6, 'repeated region index')
    print('six named regions through line', pos+1, '(not ownership counters)')

    accept = 'Player picked build template: ' + CHOICE + '1_Continue'
    decline = "PLayer picked don't build template: " + CHOICE + '2_Continue'
    decisions = [i for i, s in enumerate(lines) if s in (accept, decline)]
    require(len(decisions) == 1 and decisions[0] > pos, 'missing or mixed choice completions')
    choice = decisions[0]
    end = next((i for i, s in enumerate(lines) if s in (PHASE+'PRE_BATTLE_EVENTS', PHASE+'BATTLE')), len(lines))
    require(lines.count(PHASE+'PRE_BATTLE') == 1 and PHASE+'PRE_BATTLE' in lines[loads[0]+1:choice]
            and choice < end, 'choice outside a single confirmed deployment')
    if lines[choice] == decline:
        require(len(bindings) == 4 and not any('Object Built and have now built:' in s for s in lines),
                'build cues alongside decline')
        print('decline callback at line', choice+1, '— build not tested')
        return False
    print('build callback at line', choice+1)
    side = next((s for s in ('NORTH', 'SOUTH') if bindings[4:] == [
        f'MapData.TrenchData{s.title()}Player is: {PREFIX}{s}_000_PLAYER']), None)
    require(side is not None, 'wrong player template')
    selection = '==USING THE FOLLOWING TRENCH TEMPLATE FOR PLAYER::' + side
    ai = ('AI on the North: Using MapData.TrenchDataNorth: '+PREFIX+'NORTH_000' if side == 'SOUTH'
          else 'AI on the South: Using MapData.TrenchDataSouth is: '+PREFIX+'SOUTH_000')
    require([s for s in lines if s.startswith('AI on the ')] == [ai] and ai in lines[pos+1:choice],
            'missing or inconsistent AI dispatch cue')
    require([s for s in lines if s.startswith('==USING THE FOLLOWING TRENCH TEMPLATE')] == [selection]
            and selection in lines[choice+1:end], 'missing or conflicting player side')
    start = lines.index(selection, choice+1) + 1
    require(bindings[4] in lines[start:end], 'player binding outside deployment')
    name = bindings[4].rsplit('.', 1)[1]
    check_rows(lines[lines.index(bindings[4], start)+1:end], layouts[name])
    print(side, 'player: eight matched requests with object returns; inspect placement and joins visually')
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--server', action='store_true', help='also inspect private/work/server.txt')
    args = parser.parse_args()
    work = ROOT / 'work'
    require(ROOT.is_dir() and ROOT.resolve() == ROOT and not ROOT.stat().st_mode & 0o077,
            'need real, private directory')
    layouts = stage(work / 'input')
    print('W19 extension: 18 pinned files; no gameplay inferred')
    if args.server:
        return 0 if review(regular(work / 'server.txt').decode('utf-8-sig'), layouts) else 2
    print('input only; no trial evidence examined')
    return 0


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except Incomplete as exc:
        raise SystemExit('INCOMPLETE: ' + str(exc)) from None
    except (OSError, ValueError, RuntimeError):
        raise SystemExit('INCOMPLETE: missing or malformed private input') from None
