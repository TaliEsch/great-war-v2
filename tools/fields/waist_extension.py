"""W19 independent editor evidence. No installation, no inferred traversal."""
from io import BytesIO
import hashlib
import numpy as np
from PIL import Image

from .intake import WAIST, ROOT, collect, fetch, require

DIRECTORY='V2_WAIST_00-a4vm79tt'
RECEIPT=(6108,'a6edee85ee021964e6a95c5a037db0e205084971e354d119d525e4ec7f07dac1')
VIEWS={
    'grid':(1470040,'7561e6233b8dd5fd0ad3889f03cf8ba0fe14afdb4a68683513d7ce8f2b51fdaf'),
    'movement':(268964,'cfa251dd2d914145a64fbbc23377c47b3055b413a3695f4fde833213d1c9c9a4'),
    'regions':(245146,'36dd4ce207a89b05026a915591ae2e8921443a8b2a4828ff01ec7d198e1a19e8'),
    'ground':(270369,'e9455ebdb2be84635b8e3bc66ed08de8e9ea947a6dc878a9b915f7c8f3fcbdf0'),
    'vehicle':(269740,'91ad9d3df10d3b3e6792af668a085a01cc4e86e559cb2292afaff6733760131f'),
    'height':(55793,'c584fe1c070ac59f8b15fc2d7122511f6425902f4d8640bf01511a7c31dc57fe'),
}
BASE='V2_WAIST_00-tmp11vx6'
ORIGINAL=(6108,'ae1d9abee854286ffd95ea32d0f94e65b192d35bda368c4f4101ccb2b13b969b')
BEFORE={
    'grid':(1484501,'523b6338a51f0d24fe5fa44b6dc82612b39fa251e4f9e84de754599e855120ee'),
    'movement':(268742,'d91deff49a9247235e85ff87e709474c8af193d208ddcfc6e1f7e9f20f6d8936'),
    'regions':(244967,'3327c7feea6701d1287ae04b40ce3e364afbad9833b153eca05027a76a11ce81'),
    'ground':(269826,'b9394f31da1eca2113221c012f1c4c54b8642ea65eed55e968be0fdf90f79a69'),
    'vehicle':(269603,'128c4583f3d260bb32b70773c4f823c9eb9589ba74e47f2731645e5a439bcfd9'),
    'height':VIEWS['height'],
}
LABELS={'ground':'843bec013e73620c565b59216c47f663a4a56ce8ebb443a141589f4425ec1402',
        'vehicle':'c24648b1eedc356d94f7822ccdb235c950d4c597d859d4f3b8eeaf3f95f09974'}


def scale(top):
    # W19 audit.grid_alignment: measure terrain, not marker positions.
    band=top[810:850,540:1590,1]>34
    widths=band.shape[1]-band.argmax(axis=1)-band[:,::-1].argmax(axis=1)
    width=float(np.median(widths))
    require(band.any(axis=1).all() and np.ptp(widths)<=6 and width in (945,964,958),
            'unreviewed Waist silhouette')
    return .03796*(width/945)


def classes(raw,moves,extended):
    from tools.waist_finish.reopen import classify,fit_residual
    for key,digest in LABELS.items():
        with Image.open(BytesIO(raw[key])) as im:
            require(im.size==(1600,1600) and im.mode=='RGB' and im.format=='PNG','wrong class view')
            label=im.crop((100,794,206,817)).tobytes()
            require(hashlib.sha256(label).hexdigest()==digest,'wrong class '+key)
            pane=np.asarray(im.crop((101,369,413,754)))
            delta=(moves!=pane).any(axis=2)
            require(delta.sum()==817 and not delta[3:-3,3:-3].any(),'interior class drift')
            for view in moves,pane:
                require(set(map(tuple,view[delta]))<={(0,0,0),(255,255,255),(188,0,188)},'frame')
            green,blue,_=classify(np.asarray(im.crop((536,1428,1598,1450))))
            count={'ground':43,'vehicle':42}[key] if extended else 4829
            require(green.sum()==count,'south lip changed')
            if extended:
                fit_residual(green,blue)


def compare(files,raw):
    from .survey import surveyed,panes
    from .relief import check
    from tools.waist_finish.reopen import extension
    base=ROOT/'work'/BASE
    old=collect(WAIST,base,base/'receipt.json',*ORIGINAL)
    require(set(old)==set(files) and {k for k in old if old[k]!=files[k]}=={
        f'Data/Art/Maps/Passability/{WAIST}_SHARED.{ext}' for ext in ('cpd','gpd')},
        'expected only SHARED companions to change')
    prior={k:fetch(base,base/(k+'.png'),*v) for k,v in BEFORE.items()}
    def view(data):
        return panes(data['grid'],data['regions'],data['movement'],stem=WAIST)
    _,r,m=view(prior)
    _,region,moves=view(raw)
    require(np.array_equal(r,region) and prior['height']==raw['height'],'terrain or region drift')
    extension(m,moves)
    classes(prior,m,False)
    classes(raw,moves,True)
    a=surveyed(WAIST,old,prior)
    b=surveyed(WAIST,files,raw)
    require(a==b,'deployment drift')
    return check(WAIST,raw['height'],b[1],b[2])


if __name__=='__main__':
    base=ROOT/'work'/DIRECTORY
    print(compare(collect(WAIST,base,base/'receipt.json',*RECEIPT),
                  {k:fetch(base,base/(k+'.png'),*v) for k,v in VIEWS.items()}))
