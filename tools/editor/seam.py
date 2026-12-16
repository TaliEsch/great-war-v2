"""One private Home boundary trial. Never emit a game file or a field receipt."""
if __name__ == '__main__' and not __package__:
    from _cli import as_module
    as_module(__file__)

import argparse

import numpy as np
from PIL import Image

from tools.editor.forest import scratch, exclusive_layer, overview, TED
from tools.editor.cross_bundle import CTRL, TARGETS, ROLES, SECTORS, regions, PRIVATE, screen, require
from tools.editor.pockets import STARTS, AXES, reviewed, turns


HOME = (0,121,121)


def territory(path):
    regions(path,{CTRL: TARGETS, 'SHARED': ROLES['SHARED']},
            {CTRL:[6,7,0,3,4], 'SHARED': SECTORS['SHARED']})
    with Image.open(path) as im:
        require(im.size == (1600,1600), 'wrong camera stand')
        return np.asarray(im.convert('RGB').crop((104,521,410,898)))


def extension(old,new):
    require(old.shape == new.shape == (377,306,3), 'wrong overview crop')
    changed = (new != old).any(axis=2)
    rows,cols = np.where(changed)
    require(rows.size and not old[changed].any() and (new[changed]==HOME).all(), 'not clear to Home')
    require(222 <= cols.min() <= 227 and 261 <= cols.max() <= 268 and
            172 <= rows.min() <= 174 and rows.max() == 175, 'outside seam')
    x = slice(cols.min(),cols.max()+1)
    require(changed[rows.min():176,x].all() and (new[176,x]==HOME).all(), 'incomplete strip')
    require(not new[171,x].any() and (new[170,x]==(136,0,21)).all(), 'need gap before Village')
    return int(rows.size), (int(cols.min()),int(rows.min()),int(cols.max()),int(rows.max()))


def compare(before,after,clear):
    print('Overview pixels added and inclusive box:',extension(before,after))
    for bank,color in enumerate([(18,92,40),HOME]):
        command = STARTS[f'MARKER_PLAYER_START_{bank:03}']
        for axis in AXES:
            for sign in (-1,1):
                direction = tuple(sign*d for d in axis)
                old,new = [np.array(list(turns((m==color).all(axis=2),clear,command,direction).values()))
                           for m in (before,after)]
                require((new >= old).all(), 'loss of turn')
                if bank == 0:
                    require(np.array_equal(old,new), 'west changed')
                if bank == 1 and axis == AXES[0]:
                    require(old[:,0].sum() == 3 and new[:,0].all(), 'missing east midpoint')
                if axis == AXES[0] or (new!=old).any():
                    print('WE'[bank],direction, old.sum(axis=0), '->', new.sum(axis=0))


def capture(tag,step):
    run = screen(tag,step,PRIVATE)
    require((run/'overlay').read_text().strip() == 'pocket' and
            (run/'terrain.sha256').read_text().strip() == TED, 'wrong map')
    return run


def check(tag,save=None,reopen=None):
    folder = scratch(label='pocket')
    _,control = reviewed()
    before = territory(control/'regions.png')
    moves = overview(control,'movement')
    clear = (moves==(0,255,0)).all(axis=2)
    trial = capture(tag,'pocket')
    require(np.array_equal(territory(trial/'before.png'),before), 'wrong source terrain')
    after = territory(trial/'pocket.png')
    compare(before,after,clear)
    if save:
        written = capture(save,'pocketsave')
        require(np.array_equal(territory(written/'before.png'),before) and
                np.array_equal(territory(written/'pocket.png'),after), 'different paint before save')
        print('Separate scratch export:',exclusive_layer(folder,'POCKET'))
    if reopen:
        require(save, 'missing save proof')
        result = capture(reopen,'pocketcheck')
        require(np.array_equal(overview(result,'movement'),moves), 'movement overview mismatch')
        require(np.array_equal(territory(result/'regions.png'),after), 'changed after reload')
        print('Overview pixels retained after reopen; not an attachment test.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('tag')
    parser.add_argument('save',nargs='?')
    parser.add_argument('reopen',nargs='?')
    args = parser.parse_args()
    check(args.tag,args.save,args.reopen)
