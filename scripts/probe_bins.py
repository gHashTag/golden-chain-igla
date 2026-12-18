import os, sys

targets = [
    "/usr/bin/ls", "/usr/bin/cat", "/usr/bin/e2fsck", "/usr/sbin/e2fsck",
    "/usr/bin/fsck.ext4", "/usr/bin/sudo", "/bin/true", "/bin/echo", "/bin/sh",
    "/usr/bin/sfdisk", "/usr/bin/debugfs", "/usr/bin/tar", "/usr/bin/curl",
]

for b in targets:
    exists = os.path.exists(b)
    execres = ""
    if exists:
        try:
            rc = os.spawnv(os.P_WAIT, b, [b, "-h"])
            execres = f"exec_rc={rc}"
        except Exception as e:
            execres = f"exec_ERR={type(e).__name__}:{e}"
    sys.stderr.write(f"{b:28s} exists={exists} {execres}\n")
