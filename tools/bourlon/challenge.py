"""Only after freezing the candidate. Perturb hub registration, not anchors."""
import sys
from .screen import directory, HELD, run


if __name__ == '__main__':
    cases = {'held':HELD}
    for shift in (-280,280):
        for cut in (None,'west','east'):
            cases[f'{shift}-{cut}'] = dict(shift=shift,cut=cut,factor=2 if cut else 1)
    run(directory(sys.argv[1]),['lane'],cases)
