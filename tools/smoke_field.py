"""Extract one previously reviewed artifact. No Steam, game or prefix access."""
import hashlib
from io import BytesIO
from pathlib import Path
import sys
from xml.etree import ElementTree as ET
from zipfile import ZipFile

# Both descriptors deliberately have the same name + version. Never combine these.
FIELDS = {
    'belleau': ('V2_WAIST_00', 'field-belleau-setup-d2gd0yrm/V2-belleau-setup-private-43c95e39d43a.zip',
                'babc1441983f71bfd5f896b369c41e6e976ac61ccb9b8beaf0a90c3209fce7fa'),
    'bellicourt': ('V2_BELLICOURT_00', 'lead-editor/solo-smoke-j_rk59tz/V2-Bellicourt-private-13201fc574c4.zip',
                   '1262e7699b57ab34d8ced3dba9bfb85d34350a12d901de4003df68f305b26be0'),
}


def require(ok):
    if not ok:
        raise ValueError('unexpected field archive or destination')


def digest(data):
    return hashlib.sha256(data).hexdigest()


def files(blob, stem, pin):
    require(digest(blob) == pin)
    with ZipFile(BytesIO(blob)) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) == 21)
        require(all(not set(n.split('/')).intersection({'', '.', '..'}) and '\\' not in n for n in names))
        require({n for n in names if not n.startswith('V2/')} == {'INSTALL.md', 'REVISION.txt', 'SHA256SUMS'})
        parts = {n: z.read(n) for n in names if n != 'SHA256SUMS'}
        require(sorted(z.read('SHA256SUMS').decode('ascii').splitlines()) ==
                sorted(f'{digest(v)}  {n}' for n, v in parts.items()))
    root = ET.fromstring(parts['V2/Data/XML/V2_Fields.xml'])
    require(len(root) == 1 and root[0].get('Name') == stem and root[0].findtext('IsMultiplayerMap') == 'false')
    require(root[0].findtext('MapFileName') == stem + '.ted')
    return {n: v for n, v in parts.items() if n.startswith('V2/')}


def stage(name, run):
    storage = Path.cwd()/'work'
    root = storage/'private'
    require(root.resolve() == root and run.resolve() == run and run.parent == root)
    require(run.is_dir() and run.name.startswith(name+'.') and not (run.stat().st_mode & 0o077))
    stem, rel, pin = FIELDS[name]
    archive = storage/rel
    require(archive.resolve() == archive)
    contents = files(archive.read_bytes(), stem, pin)
    (run/'V2').mkdir(mode=0o700)
    for n, v in contents.items():
        p = run/n
        p.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        with p.open('xb') as f:
            f.write(v)
    require({str(p.relative_to(run)):p.read_bytes() for p in (run/'V2').rglob('*') if p.is_file()} == contents)
    print(name, stem, pin, len(contents), 'files')


if __name__ == '__main__':
    stage(sys.argv[1], Path(sys.argv[2]))
