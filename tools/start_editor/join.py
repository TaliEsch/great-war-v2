"""Omission-only XML delta for private inspection. No registration."""
import os
import re
from tools.bellicourt import stage
from tools.bellicourt.field import require
from tools.bellicourt_start import check as gate


def join():
    xml = gate.read(stage.HERE/stage.FIELD, 8192)
    require(stage.digest(xml) == gate.W10, 'wrong diagnostic')
    xml = re.sub(rb'    <!-- Marker-only .*? -->\n', b'', xml)
    for faction, name in zip((2, 1), gate.SEATS, strict=True):
        line = f'        <Faction>Faction{faction}</Faction>\n'.encode()
        require(xml.count(line) == 1, 'missing or ambiguous seat')
        xml = xml.replace(line, line+f'        <StartingObjectsSOB>{name}</StartingObjectsSOB>\n'.encode())
    require(gate.normalized(gate.parse(xml)) == gate.normalized(gate.expected(False)), 'join mismatch')
    return xml


if __name__ == '__main__':
    os.umask(0o077)
    gate.private_root()
    stage.snapshot(gate.PRIVATE/'field')
    path = gate.PRIVATE/'candidate'/stage.FIELD
    data = join()
    path.parent.mkdir()
    with path.open('xb') as f:
        f.write(data)
    path.chmod(0o400)
    print(path, len(data), stage.digest(data))
