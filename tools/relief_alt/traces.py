"""Hand-labelled cases. Team 1 Central unless inverted for the Allied examples."""


def traces():
    a, b = [120, 'check', 1], [240, 'check', 2]
    end = [250, 'end', None]
    gain, lose = [119, 'S', 1], [118, 'B', 0]
    blink = [[130, 'V', 2], [130, 'V', 1]]
    recover = [180, 'S', 1]
    cases = []

    def add(name, rows, status, at, human=1, accessible=True):
        value = None if status in ('unassessed', 'not observed', 'abstain') else int(status == 'complete')
        cases.append(dict(name=name, human=human, initial=dict(S=0, V=1, B=1), events=rows,
                          accessible=accessible, expect=dict(alt=value, status=status, at=at)))

    add('home', [a, b, end], 'home only', 240)
    add('keep-gain', [lose, gain, a, b, end], 'complete', 240)
    add('one-link', [lose, a, recover, recover, b, end], 'complete', 240)
    add('blink', [lose, a, *blink, recover, b, end], 'no foothold', 130)
    add('backup', [a, *blink, recover, b, end], 'complete', 240)
    add('after', [a, b, [240, 'S', 1], end], 'home only', 240)
    add('between', [a, [240, 'S', 1], b, [240, 'S', 0], end], 'complete', 240)
    add('end-first', [a, recover, [240, 'end', None], [240, 'B', 1]], 'unassessed', 240)
    add('end-last', [a, recover, b, [240, 'end', None]], 'complete', 240)
    add('short', [a, [239, 'window', None]], 'not observed', 239)
    add('blocked', [a, recover, b, end], 'abstain', None, accessible=False)
    add('allied', [a, [175, 'V', 0], b, end], 'complete', 240, 0)
    add('alone', [a, b, end], 'no majority', 240, 0)
    add('before-loss', [a, [120, 'B', 0], *blink, recover, b, end], 'no foothold', 130)
    add('after-gain', [[120, 'S', 1], a, [120, 'B', 0], *blink, b, end], 'complete', 240)
    return dict(schema=1, source='synthetic', cases=cases)
