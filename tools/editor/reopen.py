"""Keep the original evidence recipes intact when scheduling one-CPU reopens."""

def read_only(recipe, text=None):
    # Title changes before a newly loaded TED is actually painted. Menus may
    # still be unresponsive; also require a real modal before typing the SOB.
    if recipe.stem not in ('crosscheck', 'crossground', 'crossheight'):
        raise ValueError('not a read-only check')
    text = recipe.read_text() if text is None else text
    original = 'wait 7\nexpect terrain V2_BELLICOURT_00.ted - <no server object file>\nclick 22 37\nwait 1\nclick 111 156\nwait 2\nexpect object Open\n'
    if text.count(original) != 1:
        raise ValueError('unknown object menu sequence')
    if recipe.stem != 'crosscheck':
        text = text.replace('wait 9\nclick 22 37', 'wait 17\nclick 22 37', 1).replace('click 83 83', 'dialog 83 83 Open', 1)
    return text.replace(original, original.replace('wait 7', 'wait 16').replace(
        'wait 1\nclick 111 156', 'wait 2\ndialog 111 156 Open'))
