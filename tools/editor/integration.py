"""A private regression kit, not the first trial and not the release build."""
import csv
from io import BytesIO, StringIO
import xml.etree.ElementTree as ET
from zipfile import ZipFile

from tools.package import WORK, digest

PREVIEW = ('preview-fj83kx5_/V2-offline-9aef61870bbb.zip',
           'a39e724da2597ad6c45f90ecca22066d6e94bb29ec785db08cc36b2c7ce56b8e')
SOLO = ('lead-editor/solo-smoke-j_rk59tz/V2-Bellicourt-private-13201fc574c4.zip',
        '1262e7699b57ab34d8ced3dba9bfb85d34350a12d901de4003df68f305b26be0')
COMBINED = '1d50fc5b9b9d55f4890dd6b0d09b17a79d5688ddcf98767893eda5055b1d576c'
META = 'TheGreatWar_Mod.xml'
CSV = 'Data/Text/V2.csv'
FIELDS = 'Data/XML/V2_Fields.xml'


def original(pin):
    path = WORK / pin[0]
    if path.resolve() != path or not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError('not a private archive')
    raw = path.read_bytes()
    if digest(raw) != pin[1]:
        raise ValueError('private control changed')
    with ZipFile(BytesIO(raw)) as z:
        return {n[3:]:z.read(n) for n in z.namelist() if n.startswith('V2/')}


def compare(files, first, second):
    # Only the manager has a separate identity; all card content must agree.
    if files.keys() != first.keys() | second.keys():
        raise ValueError('unexpected payload')
    for source in (first,second):
        for k in source.keys() - {META, 'TheGreatWar_Mod.jpg', CSV, FIELDS}:
            if files[k] != source[k]:
                raise ValueError('solo payload mismatch: '+k)

    def rows(source):
        return list(csv.reader(StringIO(source[CSV].decode('utf-16'), newline=''), strict=True))
    left,right = rows(first),rows(second)
    if left[0] != right[0] or rows(files) != left + right[1:]:
        raise ValueError('changed assignment or field text')

    def entries(source):
        return [ET.canonicalize(ET.tostring(i),strip_text=True) for i in ET.fromstring(source[FIELDS])]
    if entries(files) != entries(first) + entries(second):
        raise ValueError('changed field registration')


def prepare(files):
    sums = ''.join(f'{digest(v)}  V2/{k}\n' for k,v in sorted(files.items()))
    if digest(sums.encode('ascii')) != COMBINED:
        raise ValueError('not the reviewed three-card stage')
    compare(files, original(PREVIEW), original(SOLO))
    meta = ET.fromstring(files[META])
    meta.find('ModInfo/VersionLow').text = '5'
    meta.find('ModInfo/Description').text = (
        'PRIVATE TEST. Bellicourt skirmish plus two assignments on stock maps. English.')
    files[META] = ET.tostring(meta, encoding='utf-8', xml_declaration=True)+b'\n'
