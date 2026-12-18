#!/usr/bin/env python3
# detach_launch.py <workdir> <logfile> <cmd...>
# Start cmd in a NEW SESSION (os.setsid) fully detached from the caller:
# survives terminal/process-group kills; stdout+stderr -> logfile, stdin -> /dev/null.
import os, sys

wd, lf = sys.argv[1], sys.argv[2]
cmd = sys.argv[3:]
pid = os.fork()
if pid == 0:
    os.setsid()
    fd = os.open(lf, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    os.dup2(fd, 1)
    os.dup2(fd, 2)
    devnull = os.open(os.devnull, os.O_RDONLY)
    os.dup2(devnull, 0)
    os.chdir(wd)
    os.execvp(cmd[0], cmd)
else:
    print(pid)
