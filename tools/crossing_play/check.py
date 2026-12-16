"""Ordinary Bellicourt 0.4 only. Read a private handoff and optionally check
one redacted transcription on stdin. Never launches, reads logs or writes files.
"""
import argparse
from hashlib import sha256
from pathlib import Path
import re
import sys


PIN = '8979866748a3cc6c91738f6627d0ded8236bd53992a832a845c1e56e6d133460'
SITES = ('west HQ', 'Station', 'Village', 'Crossing', 'east HQ')
INITIAL = 'AACCC'


def require(condition, message):
    if not condition:
        raise ValueError(message)


def authenticate(root):
    root = root.absolute()
    require(root.resolve() == root and root.is_dir(), 'need a real private handoff directory')
    manifest = root / 'SHA256SUMS'
    require(not manifest.is_symlink() and manifest.is_file(), 'missing or linked manifest')
    data = manifest.read_bytes()
    require(sha256(data).hexdigest() == PIN, 'not the ordinary W23 manifest')
    expected = {manifest: PIN}
    for line in data.decode('ascii').splitlines():
        digest, name = line.split('  ')
        expected[root / name] = digest
    directories = {d for p in expected for d in p.parents if d.is_relative_to(root)}
    for directory, children, files in root.walk(on_error=raise_error):
        require(directory in directories, 'unexpected directory')
        for name in children + files:
            path = directory / name
            require(not path.is_symlink(), 'linked entry')
            if name in files:
                require(path in expected and path.is_file(), 'unexpected file')
                require(sha256(path.read_bytes()).hexdigest() == expected.pop(path),
                        'changed file: ' + name)
    require(not expected, 'incomplete handoff')


def raise_error(error):
    raise error


def tally(owners, seat):
    human = owners.count(seat)
    return f'Allied:Central {owners.count("A")}:{owners.count("C")} / human:AI {human}:{5-human}'


def review(lines, seat):
    # Stop at the first isolated non-HQ transition. Do not combine games,
    # infer unseen owners or turn a contest into a change.
    previous = -1
    clocks = [[], []]
    changed = None
    held = False
    for i, line in enumerate(lines):
        match = re.fullmatch(r'([0-9]{1,9}) (open|clear|flip|held) ([AC]{5})(?: ([0-9]{2,3}):([0-5][0-9]))?', line)
        require(match, f'check redacted row {i+1}')
        frame, event, owners, minute, second = match.groups()
        require(int(frame) > previous, 'frames must increase within one run')
        previous = int(frame)
        require((i == 0) == (event == 'open'), 'need one opening frame first')
        require((event == 'clear') == (minute is not None), 'clock on clear samples only')
        if event == 'flip':
            diff = [j for j, (a, b) in enumerate(zip(INITIAL, owners)) if a != b]
            require(changed is None and len(diff) == 1 and diff[0] in (1, 2, 3),
                    'not an isolated first point change')
            changed = owners
            print('Candidate:', SITES[diff[0]], tally(owners, seat))
        require(owners == (changed or INITIAL), 'unexpected opening or other owner change')
        if event == 'open':
            print('Transcribed opening:', tally(owners, seat))
        elif event == 'held':
            require(changed and not held, 'need one distinct confirmation after flip')
            held = True
        elif event == 'clear':
            require(not changed or held, 'confirm the owner before checking resumption')
            clocks[int(held)].append(60 * int(minute) + int(second))

    for label, times in zip(('Before', 'After'), clocks):
        if len(times) < 2:
            print(label + ': insufficient uncontested live clock samples')
        else:
            require(all(a > b for a, b in zip(times, times[1:])),
                    label + ': clock stalled or rose; check speed, contests, pause and HUD')
            print(f'{label}: {len(times)} samples, displayed decrease {times[0]-times[-1]}s')
    require(held and min(map(len, clocks)) >= 2, 'incomplete change or clock evidence')
    require(clocks[1][0] <= clocks[0][-1], 'clock increased across change')
    print('Consistent transcription only. Verify frames, cause and script separately.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('handoff', type=Path, help='directory with pinned SHA256SUMS and V2/')
    parser.add_argument('--seat', choices='AC', help='human A=Allied or C=Central; read observations from stdin')
    args = parser.parse_args()
    authenticate(args.handoff)
    print('Ordinary V2_BELLICOURT_00: 18 files match. Not evidence of a game run.')
    print('Owner order:', ', '.join(SITES))
    print('Expected opening:', INITIAL, '(including HQ); human SOUTH=Allied, NORTH=Central')
    if args.seat:
        data = sys.stdin.buffer.read(4097)
        require(len(data) <= 4096, 'need one short transcription, not a log')
        review(data.decode('ascii').splitlines(), args.seat)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit('Review required: ' + str(error))
