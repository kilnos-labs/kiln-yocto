#!/usr/bin/env python3
# Run a command as a child subreaper that reaps every orphan, as an init
# (or Kiln's builder's bash pid 1) does: kiln-testbuild's pid 1 is
# "sleep infinity", which leaves exited orphans as zombies. Exit: the
# command's status.
import ctypes, os, sys
PR_SET_CHILD_SUBREAPER = 36
if ctypes.CDLL(None, use_errno=True).prctl(PR_SET_CHILD_SUBREAPER, 1, 0, 0, 0) != 0:
    sys.exit("reaper: prctl failed")
pid = os.fork()
if pid == 0:
    os.execvp(sys.argv[1], sys.argv[1:])
rc = 1
while True:
    try:
        p, st = os.wait()
    except ChildProcessError:
        break
    if p == pid:
        rc = os.waitstatus_to_exitcode(st)
        rc = rc if rc >= 0 else 128 - rc
        break                      # the command is done: don't wait for leftovers
sys.exit(rc)
