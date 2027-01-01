"""Linux runner transactions: checked reads and durable, same-device exclusive moves."""

import ctypes
import fcntl
import hashlib
import os
import stat

AT_FDCWD = -100
RENAME_NOREPLACE = 1
renameat2 = ctypes.CDLL(None, use_errno=True).renameat2
renameat2.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
renameat2.restype = ctypes.c_int


def require(ok):
    if not ok:
        raise ValueError("guard refused")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def regular(path, limit, *, dir_fd=None, mode=None, lock=False):
    def opener(name, flags):
        return os.open(name, flags | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=dir_fd)

    info = os.stat(path, dir_fd=dir_fd, follow_symlinks=False)
    require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and info.st_uid == os.getuid() and info.st_size <= limit)
    with open(path, "rb", opener=opener) as f:
        if lock:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        now = os.fstat(f.fileno())
        require(os.path.samestat(info, now) and now.st_nlink == 1 and now.st_uid == os.getuid())
        require(mode is None or stat.S_IMODE(now.st_mode) == mode)
        data = f.read(limit + 1)
    require(len(data) == info.st_size)
    return data


def directory(path):
    """Stable directory identity, including across a rename. Never follow a link."""
    try:
        s = path.lstat()
    except FileNotFoundError:
        return None
    require(stat.S_ISDIR(s.st_mode) and s.st_uid == os.getuid() and not s.st_mode & 0o022)
    return f"{s.st_dev}:{s.st_ino}"


def move(src, dst):
    # Linux renameat2(AT_FDCWD, ..., RENAME_NOREPLACE); never copy across devices.
    if renameat2(AT_FDCWD, os.fsencode(src), AT_FDCWD, os.fsencode(dst), RENAME_NOREPLACE):
        raise OSError(ctypes.get_errno(), "rename refused")
    for parent in {src.parent, dst.parent}:
        sync(parent)


def sync(path):
    fd = os.open(path, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)
