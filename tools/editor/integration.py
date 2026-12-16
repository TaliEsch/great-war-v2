"""A private regression kit, not the first trial and not the release build."""

import xml.etree.ElementTree as ET

from tools.twwf.package import KITS, META, checksums, compare, digest, original, payload

PREVIEW = (
    "preview-advkxu4v/V2-offline-46a7e4db0a81.zip",
    "34be696e10dede2b65e7519d13da9adfe87f3219256f0c4f31d00e4bf83f2855",
)
COMBINED = "e24e804e50254019b862aabf25174ac7d482546160e7216747fc6f603a37bcfa"


def prepare(files):
    sums = checksums(payload(files))
    if digest(sums) != COMBINED:
        raise ValueError("not the reviewed three-card stage")
    compare(files, original(PREVIEW), original(KITS["bellicourt"][1:]))
    meta = ET.fromstring(files[META])
    meta.find("ModInfo/VersionLow").text = "5"
    meta.find(
        "ModInfo/Description"
    ).text = "PRIVATE TEST. Bellicourt skirmish plus two assignments on stock maps. English."
    files[META] = ET.tostring(meta, encoding="utf-8", xml_declaration=True) + b"\n"
