import os, struct, sys

fd = os.open("/usr/lib/python3.11/lib-dynload", os.O_RDONLY | os.O_DIRECTORY)
buf = b""
try:
    while True:
        chunk = os.read(fd, 4096)
        if not chunk:
            break
        buf += chunk
        if len(buf) > 1 << 20:
            break
except OSError as e:
    sys.stderr.write("read ERR: %s\n" % e)

sys.stderr.write("raw bytes: %d\n" % len(buf))
off = 0
names = []
while off + 19 <= len(buf):
    ino, off2, reclen, typ = struct.unpack_from("QBBxB", buf, off)
    if reclen == 0 or off + reclen > len(buf):
        break
    name = buf[off + 19:off + reclen].split(b"\x00")[0].decode(errors="replace")
    if name not in (".", ".."):
        names.append((name, typ))
    off += reclen

sys.stderr.write("entries parsed: %d\n" % len(names))
for nm, t in names[:20]:
    sys.stderr.write("  %s %s\n" % (nm, hex(t)))
