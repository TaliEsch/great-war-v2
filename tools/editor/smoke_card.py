"""Original private mod-manager artwork. No stock graphics or game data."""
from io import BytesIO
from PIL import Image, ImageDraw, ImageFont


def artwork(depth, solo):
    # A north-up diagram of the *skirmish* field, deliberately without owner
    # colours: Faction1 and Faction2 mean different things to either seat.
    ink, grid, gold, paper = '#172e33', '#295052', '#e9bc75', '#fff2d8'
    image = Image.new('RGB', (1200, 858), ink)
    pen = ImageDraw.Draw(image)

    def caption(x, y, size, text, colour=paper, face='Sans', limit=1040):
        font = ImageFont.truetype(f'DejaVu{face}-Bold.ttf', size)
        assert pen.textlength(text, font) < limit
        pen.text((x, y), text, font=font, fill=colour, anchor='lm')

    for y in (76, 782):
        pen.line((80, y, 1120, y), gold, 4)
    caption(80, 138, 34, 'THE GREAT WAR   /   V2', gold)
    caption(840, 138, 32, 'PRIVATE TEST', gold, limit=280)
    caption(76, 266, 98, 'Bellicourt', face='Serif', limit=635)
    caption(80, 374, 47, 'Three approaches', limit=590)
    caption(80, 534, 36, 'DEPLOYMENT', gold)
    caption(80, 604, 45, '16 pieces' if depth else '6 pieces')
    caption(80, 718, 30, 'SINGLE FIELD' if solo else 'ALSO INCLUDES BELLEAU WOOD AND CAMBRAI', gold)

    for i in range(7):
        x = 724+64*i
        y = 234+64*i
        pen.line((x, 218, x, 634), grid, 2)
        pen.line((708, y, 1124, y), grid, 2)
    for i, y in enumerate((283, 420, 580)):
        pen.line([(709, y+(-42, 25, 22)[i]), (912, y), (1122, y-(54, 54, 22)[i])], '#a09e83', 6)
    # Interrupted canal cut; the pale band at the southern claim is the deck.
    for top, bottom in ((475, 565), (596, 641)):
        pen.line((916, top, 916, bottom), '#71adba', 17)
    for x, y in ((911, 283), (921, 420), (916, 580)):
        pen.ellipse((x-18, y-18, x+18, y+18), ink, gold, 6)
        pen.ellipse((x-6, y-6, x+6, y+6), paper)
    raw = BytesIO()
    image.resize((600, 429), Image.Resampling.LANCZOS).save(raw, format='JPEG', quality=94)
    return raw.getvalue()
