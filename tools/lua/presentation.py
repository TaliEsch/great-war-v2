"""Generate our own mod card and official UTF-16 text table."""
import csv
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

mod = Path(__file__).resolve().parents[2] / 'mod'
languages = '''ENGLISH UNITED_KINGDOM GERMAN FRENCH SPANISH ITALIAN JAPANESE
KOREAN CHINESE RUSSIAN POLISH THAI CZECH TURKISH PORTUGUESE HUNGARIAN DUTCH_NL
ARABIC ROMANIAN CHINESE_TAIWAN'''.split()
strings = {
    'TEXT_V2_CAMBRAI': 'V2 | Cambrai: A line in the balance',
    'TEXT_V2_CAMBRAI_DESC': 'November 1917 on French Farms. At 180s keep one home point and match your starting total. Recover a loss or take an enemy point. HQ and neutral starts excluded. Separate bonus clock; normal victory. Try Central Powers.',
    'TEXT_V2_BELLEAU': 'V2 | Belleau Wood: A foothold',
    'TEXT_V2_BELLEAU_DESC': 'June 1918 on French Woods. Take an enemy starting point (not HQ) and hold that same point for 60s. Losing it resets its clock. Separate bonus clock; normal victory. Try the Allies.',
}
with (mod / 'Data/Text/V2.csv').open('w', encoding='utf-16', newline='') as f:
    writer = csv.writer(f, quoting=csv.QUOTE_ALL)
    writer.writerow(['TEXT ID', 'AUDIO TAG', 'CHARACTER', *languages])
    for tag, text in strings.items():
        writer.writerow([tag, '', '', *([text] * len(languages))])

card = Image.new('RGB', (1200, 858), '#172e33')
d = ImageDraw.Draw(card)
for i in range(-8, 17):
    d.arc((500-30*i, -180-21*i, 1320+30*i, 540+21*i), 55, 275, '#295052', 3)
for y in (71, 774):
    d.line((80, y, 1120, y), '#be9456', 4)
for y, size, text, color in [(102, 38, 'WESTERN FRONT   /   TACTICAL STUDIES', '#dbb77c'),
                              (276, 86, 'THE GREAT WAR', '#f8ecd3'),
                              (370, 230, 'V2', '#f8ecd3'),
                              (699, 34, 'BELLEAU WOOD   /   CAMBRAI         1917-18', '#dbb77c')]:
    d.text((80, y), text, font=ImageFont.truetype('DejaVuSerif-Bold.ttf', size), fill=color)
card.resize((600, 429), Image.Resampling.LANCZOS).save(mod / 'TheGreatWar_Mod.jpg', quality=94)
