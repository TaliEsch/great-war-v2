"""Reject a road/seam collision before the trial. Never certify a map this way."""
from pathlib import Path
import numpy as np
from clearances import check


def projected(x,y):
    return round(156+(x-1067)*.301),round(192.5+(y-828)*.302)


if __name__=='__main__':
    mask=np.zeros((385,312),bool)
    for line in Path(__file__).with_name('outer.steps').read_text().splitlines():
        if line.startswith('paint '):
            x,y,r,b,*_=map(int,line.split()[1:])
            i,j=projected(x,y)
            a,c=projected(r,b)
            print((x,y,r,b),'->',(i,j,a,c))
            mask[j-2:c+2,i-2:a+2]=True
    check(mask)
