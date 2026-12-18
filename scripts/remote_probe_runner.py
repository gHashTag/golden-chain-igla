import base64, os, sys

B64 = os.environ.get("PROBE_B64", "")
out = "/dev/shm/probe.py"
try:
    data = base64.b64decode(B64)
except Exception as e:
    sys.stderr.write("b64 decode err: %s\n" % e)
    raise SystemExit(1)

try:
    with open(out, "wb") as f:
        f.write(data)
    sys.stderr.write("wrote %d bytes to %s\n" % (len(data), out))
except Exception as e:
    sys.stderr.write("write err: %s\n" % e)
    raise SystemExit(1)

try:
    os.execv("/usr/bin/python3", ["python3", "-S", out])
except Exception as e:
    sys.stderr.write("exec err: %s\n" % e)
    raise SystemExit(1)
