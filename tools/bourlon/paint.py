"""Original November stubble, chalk roads, separate preview and placement key."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from .field import D, SIZE, box, pixel, masks


def routes(d, widths, inks):
    for width, ink in zip(widths, inks, strict=True):
        for i, road in enumerate(D['roads']):
            d.line(list(map(pixel,road)),ink,width+(2 if i in (0,1) else 0),joint='curve')


def road_mask():
    im = Image.new('L',SIZE)
    routes(ImageDraw.Draw(im),[7],[255])
    return np.asarray(im,bool)


def earth():
    # Warped, staggered field strips. No placement, trees or movement input.
    rng = np.random.default_rng(19171123)
    y,x = np.indices(SIZE[::-1])
    u = x-.21*y+3*np.sin(y/36)
    v = y+.17*x+5*np.sin(u/72)
    row = np.floor(v/34).astype(int)
    col = np.floor((u+53*(row%3))/124).astype(int)+2
    soil = np.array([(201,180,143),(224,210,167),(215,196,153),(174,178,136),
                     (198,192,149),(192,165,136),(187,181,139),(217,211,172)])
    tint = soil[rng.integers(0,len(soil),(32,10))[row,col]]
    light = 4*np.sin(v*1.53)+3*np.sin(u*.12)+rng.normal(0,6,x.shape)
    light -= np.where(v%34 < 1.6,17,0)
    light -= 19*np.exp(-((y-417)/125)**2-((x-344)/134)**2)
    im = Image.fromarray(np.clip(tint+light[...,None],0,255).astype('uint8'))
    d = ImageDraw.Draw(im)
    # Rail bed, village yards and chalk lanes read as ground, never flags.
    track = list(map(pixel,D['rail']))
    for width,ink in [(8,'#917e67'),(5,'#5c5551'),(2,'#bea68c')]:
        d.line(track,ink,width,joint='curve')
    for rect in D['village']:
        (l,t),(r,b) = box(rect)
        d.rectangle((l,t,r,b),'#b99372')
        for a in range(l+2,r-3,8):
            d.rectangle((a,t+2,a+4,b-2),'#8c6250')
            d.rectangle((a,t+2,a+1,b-2),'#cf9272')
    routes(d,[7,4],['#997758','#fae7bb'])
    return im.filter(ImageFilter.GaussianBlur(.7))


def preview(z,ground):
    dy,dx = np.gradient(z.astype(float))
    # Hillshade uses smoothed relief only; no tactical symbology.
    shade = Image.fromarray(np.clip(148+130*(dx+dy),0,255).astype('uint8'))
    diffuse = np.asarray(shade.filter(ImageFilter.GaussianBlur(5)))/155
    im = Image.fromarray(np.clip(np.asarray(ground)*diffuse[...,None],0,255).astype('uint8'))
    wood,_,_ = masks('lane')
    # Proposed stands only on the preview and guide. Set back at paths.
    rng = np.random.default_rng(19171124)
    d = ImageDraw.Draw(im)
    yy,xx = np.nonzero(wood)
    for i in rng.choice(len(xx),len(xx)//15,replace=False):
        x,y = int(xx[i]),int(yy[i])
        d.ellipse((x-2,y-1,x+3,y+4),'#514933')
        d.ellipse((x-3,y-3,x+2,y+2),rng.choice(['#566140','#75673c','#8d804c','#657147']))
    return im.resize((1024,1024),Image.Resampling.LANCZOS).convert('RGBA')


def guide(ground,points):
    im = Image.blend(ground,Image.new('RGB',SIZE,'#f7f1de'),.44)
    wood,plug,town = masks('lane')
    for mask,colour in [(wood,'#627449'),(plug,'#334b34'),(town,'#954e32')]:
        im.paste(colour,mask=Image.fromarray(mask))
    dark = '#20282c'
    d = ImageDraw.Draw(im)
    for _,*rect in D['regions'].values():
        d.rectangle(box(rect),outline='#794c86',width=2)
    for x,y,ink in [(12440,15540,dark),(11400,14500,'#af6a0a')]:
        d.rectangle(box((-x,-y,x,y)),outline=ink,width=2)
    for i in range(10):
        d.line((points['m'+str(i)]['pixel'], points['e'+str(i)]['pixel']),dark,2)
    for key,item in points.items():
        x,y = item['pixel']
        r = item['pad']//40
        if key.startswith('e'):
            d.ellipse((x-5,y-5,x+5,y+5),dark)
            continue
        rect = (x-r,y-r,x+r,y+r)
        if key.startswith('m'):
            d.ellipse(rect,'#e79015',dark,2)
            label = key[1:]
        else:
            label = D['commands'][key][0] if key in 'SN' else key
            d.rectangle(rect,outline=dark,width=2)
            d.ellipse((x-16,y-16,x+16,y+16),'#21557e' if key in 'ABS' else '#903340',dark,2)
        d.text((x,y),label, dark if key.startswith('m') else 'white',
               font=ImageFont.load_default(size=13),anchor='mm')
    d.polygon([(15,5),(7,24),(15,19),(23,24)],dark)
    d.text((15,33),'N',dark,font=ImageFont.load_default(size=14),anchor='mm')
    return im
