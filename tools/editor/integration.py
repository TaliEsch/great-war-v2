"""A private regression kit, not the first trial and not the release build."""
import xml.etree.ElementTree as ET

from tools.twwf.package import KITS, META, compare, digest, original

PREVIEW = ('preview-fj83kx5_/V2-offline-9aef61870bbb.zip',
           'a39e724da2597ad6c45f90ecca22066d6e94bb29ec785db08cc36b2c7ce56b8e')
COMBINED = '1d50fc5b9b9d55f4890dd6b0d09b17a79d5688ddcf98767893eda5055b1d576c'


def prepare(files):
    sums = ''.join(f'{digest(v)}  V2/{k}\n' for k,v in sorted(files.items()))
    if digest(sums.encode('ascii')) != COMBINED:
        raise ValueError('not the reviewed three-card stage')
    compare(files, original(PREVIEW), original(KITS['bellicourt'][1:]))
    meta = ET.fromstring(files[META])
    meta.find('ModInfo/VersionLow').text = '5'
    meta.find('ModInfo/Description').text = (
        'PRIVATE TEST. Bellicourt skirmish plus two assignments on stock maps. English.')
    files[META] = ET.tostring(meta, encoding='utf-8', xml_declaration=True)+b'\n'
