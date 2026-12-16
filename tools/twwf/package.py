"""Private V2 archive I/O and field composition. Never installs or launches."""
import csv
from io import BytesIO, StringIO
import xml.etree.ElementTree as ET
import hashlib
import os
from pathlib import Path
import stat
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / 'work'
META = 'TheGreatWar_Mod.xml'
CSV = 'Data/Text/V2.csv'
FIELDS = 'Data/XML/V2_Fields.xml'


KITS = {
    'belleau': ('V2_WAIST_00', 'field-belleau-setup-d2gd0yrm/V2-belleau-setup-private-43c95e39d43a.zip',
                'babc1441983f71bfd5f896b369c41e6e976ac61ccb9b8beaf0a90c3209fce7fa'),
    'bellicourt': ('V2_BELLICOURT_00', 'lead-editor/solo-smoke-j_rk59tz/V2-Bellicourt-private-13201fc574c4.zip',
                   '1262e7699b57ab34d8ced3dba9bfb85d34350a12d901de4003df68f305b26be0'),
}


def require(ok):
    """Reject a changed kit even under optimized Python."""
    if not ok:
        raise ValueError('unexpected field archive or destination')


def git(*args):
    """Read repository metadata relative to the project root."""
    return subprocess.check_output(['git', *args], cwd=ROOT)


def digest(data):
    """Return an archive or member SHA-256 in manifest format."""
    return hashlib.sha256(data).hexdigest()


def archive_check(files, out, basename, validate):
    """Seal a single ZIP in a fresh directory beneath WORK after extracted checks."""
    safe_names([basename, *files])
    require(Path(basename).name == basename and basename.endswith('.zip'))
    require(WORK in out.parents and out.resolve() == out and out.is_dir() and not any(out.iterdir()))
    # Extract only our exact, verified entries. Execute the extracted scripts, not mod/.
    tmp = out / 'UNVERIFIED.part'
    with zipfile.ZipFile(tmp, 'x') as z:
        for name, data in sorted(files.items()):
            item = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            item.compress_type = zipfile.ZIP_DEFLATED if name.startswith('V2/Data/Art/') else zipfile.ZIP_STORED
            item.external_attr = 0o100600 << 16
            z.writestr(item, data)
    with zipfile.ZipFile(tmp) as z:
        if z.namelist() != sorted(files):
            raise ValueError('Unexpected archive layout')
        for name, data in files.items():
            if z.read(name) != data:
                raise ValueError('Archive mismatch: ' + name)
            z.extract(name, out)
    subprocess.run(['sha256sum', '-c', '--quiet', 'SHA256SUMS'], cwd=out, check=True)
    validate(out / 'V2')
    if {p.relative_to(out).as_posix():p.read_bytes() for p in out.rglob('*')
            if p != tmp and p.is_file()} != files:
        raise ValueError('Extracted snapshot changed')
    archive = out / basename
    tmp.rename(archive)
    pin = (archive.relative_to(WORK), digest(archive.read_bytes()))
    print(pin[1], archive.relative_to(ROOT))
    return pin


def payload(files):
    """Put the mod files under the single installable V2 folder."""
    return {'V2/'+k:v for k,v in files.items()}


def checksums(files):
    """List members in stable order for the extracted sha256sum check."""
    return ''.join(f'{digest(v)}  {k}\n' for k,v in sorted(files.items())).encode('ascii')


def revision(guide):
    """Require clean build inputs and a user-private ignored output root."""
    info = WORK.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or stat.S_IMODE(info.st_mode) != 0o700:
        raise ValueError('Use a private, real 0700 work directory owned by this user')
    git('check-ignore', '-q', 'work/preview-probe')
    if git('status', '--porcelain', '--untracked-files=all', '--', 'mod', guide, 'tools', 'maps'):
        raise ValueError('Commit the payload, guide and tools first')
    return git('rev-parse', 'HEAD').decode('ascii').strip()


def original(pin, *, stem=None):
    """Authenticate a private ZIP before decoding its mod, optionally a single field."""
    safe_names([str(pin[0])])
    path = WORK / pin[0]
    if not path.is_relative_to(WORK) or path.resolve() != path or not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError('not a private archive')
    raw = path.read_bytes()
    if digest(raw) != pin[1]:
        raise ValueError('private control changed')
    with zipfile.ZipFile(BytesIO(raw)) as z:
        names = z.namelist()
        require(len(names) == len(set(names)))
        safe_names(names)
        require({n for n in names if not n.startswith('V2/')} == {'INSTALL.md', 'REVISION.txt', 'SHA256SUMS'})
        parts = {n: z.read(n) for n in names if n != 'SHA256SUMS'}
        require(z.read('SHA256SUMS') == checksums(parts))
    files = {n[3:]:v for n,v in parts.items() if n.startswith('V2/')}
    if stem:
        root = ET.fromstring(files[FIELDS])
        require(len(files) == 18 and len(root) == 1 and root[0].get('Name') == stem)
        require(root[0].findtext('IsMultiplayerMap') == 'false' and root[0].findtext('MapFileName') == stem+'.ted')
    return files


def rows(source):
    """Decode the game's UTF-16 CSV without translating record separators."""
    return list(csv.reader(StringIO(source[CSV].decode('utf-16'), newline=''), strict=True))


def compare(files, first, second):
    """Only the manager has a separate identity; all card content must agree."""
    if files.keys() != first.keys() | second.keys():
        raise ValueError('unexpected payload')
    for source in (first,second):
        for k in source.keys() - {META, 'TheGreatWar_Mod.jpg', CSV, FIELDS}:
            if files[k] != source[k]:
                raise ValueError('solo payload mismatch: '+k)

    left,right = rows(first),rows(second)
    if left[0] != right[0] or rows(files) != left + right[1:]:
        raise ValueError('changed assignment or field text')

    def entries(source):
        """Ignore XML formatting, not field content or ordering."""
        return [ET.canonicalize(ET.tostring(i),strip_text=True) for i in ET.fromstring(source[FIELDS])]
    if entries(files) != entries(first) + entries(second):
        raise ValueError('changed field registration')


def manager_frame():
    """Create a common private Mod Manager frame without game art."""
    from PIL import Image, ImageDraw, ImageFont
    ink, gold, paper = '#172e33', '#e9bc75', '#fff2d8'
    image = Image.new('RGB', (1200, 858), ink)
    pen = ImageDraw.Draw(image)

    def caption(x, y, size, text, colour=paper, face='Sans', limit=1040):
        """Fit a label within its reserved column."""
        font = ImageFont.truetype(f'DejaVu{face}-Bold.ttf', size)
        if pen.textlength(text, font) >= limit:
            raise ValueError("manager caption too long")
        pen.text((x, y), text, font=font, fill=colour, anchor='lm')

    for y in (76, 782):
        pen.line((80, y, 1120, y), gold, 4)
    caption(80, 138, 34, 'THE GREAT WAR   /   V2', gold)
    caption(840, 138, 32, 'PRIVATE TEST', gold, limit=280)
    return image, pen, caption


def manager_jpeg(image):
    """Match the sample RGB manager tile dimensions and baseline encoding."""
    from PIL import Image
    raw = BytesIO()
    image.resize((600, 429), Image.Resampling.LANCZOS).save(raw, format='JPEG', quality=94)
    return raw.getvalue()


def compose(first, second, tile, description, minor):
    """Join two checked registrations under one new manager identity, never overlay mods."""
    files = first | second
    if len({name.casefold() for name in files}) != len(files):
        raise ValueError('case-insensitive file collision')
    fields = ET.fromstring(first[FIELDS])
    fields.extend(ET.fromstring(second[FIELDS]))
    ids = [entry.get('Name').upper() for entry in fields]
    if len(set(ids)) != len(ids):
        raise ValueError('duplicate field')
    data = StringIO(newline='')
    lines = rows(first) + rows(second)[1:]
    if len({row[0].upper() for row in lines}) != len(lines):
        raise ValueError('duplicate text key')
    csv.writer(data, quoting=csv.QUOTE_ALL).writerows(lines)
    files[CSV] = data.getvalue().encode('utf-16')
    meta = ET.fromstring(first[META])
    meta.find('ModInfo/VersionLow').text = minor
    meta.find('ModInfo/Description').text = description
    for name, root in ((META, meta), (FIELDS, fields)):
        ET.indent(root)
        files[name] = ET.tostring(root, encoding='utf-8', xml_declaration=True)+b'\n'
    files['TheGreatWar_Mod.jpg'] = tile
    compare(files, first, second)
    return files


def stage(folder, files):
    """Write a fresh private mod tree from authenticated members and check the readback."""
    safe_names(files)
    folder.mkdir(mode=0o700)
    for name, data in files.items():
        path = folder/name
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        with path.open('xb') as f:
            f.write(data)
    require(readback(folder) == files)


def readback(folder):
    """Read only a newly staged tree, not the source checkout."""
    return {p.relative_to(folder).as_posix():p.read_bytes() for p in folder.rglob('*') if p.is_file()}


def safe_names(files):
    """Reject path traversal and ambiguous archive member names before writing."""
    for name in files:
        path = Path(name)
        if (path.is_absolute() or '..' in path.parts or str(path) != name or '\\' in name
                or not path.parts or not name.isascii() or not name.isprintable()):
            raise ValueError(f'Unsafe snapshot member: {name!r}')
