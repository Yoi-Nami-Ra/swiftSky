"""021: the two steps of probe-common.sh's COUNTS run that plain lldb commands cannot do reliably.

Loaded with `command script import`; both expect lldb's asynchronous mode.
"""

import time

import lldb


def _process():
    return lldb.debugger.GetSelectedTarget().GetProcess()


def _wait_until_stopped(seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if _process().GetState() == lldb.eStateStopped:
            return True
        time.sleep(0.05)
    return False


def stop():
    """Stops the process and leaves it stopped.

    `process interrupt` fails with "Process is not running" when it lands while lldb handles an
    auto-continue breakpoint, and `--batch` then skips every later command, `breakpoint list` included.
    Here that failure is tried again, and the stop must last, so a breakpoint's own short stop is not
    taken for it.
    """
    end = time.monotonic() + 20
    while time.monotonic() < end:
        _process().Stop()
        if _wait_until_stopped(1):
            time.sleep(0.5)
            if _process().GetState() == lldb.eStateStopped:
                return
        time.sleep(0.05)
    print("probe: the process did not stop")


def wait_for_first_frame(seconds):
    """Runs the process until it presents a frame, at most `seconds`, and leaves it stopped there.

    The app may still be building its renderer when lldb attaches; those creations are not per-frame ones.
    With no frame in time it only says so: the COUNTS then fail with "no frame was presented".
    """
    first = lldb.debugger.GetSelectedTarget().BreakpointCreateByRegex(r"^-\[[A-Za-z0-9_]+ presentDrawable:\]$")
    _process().Continue()
    time.sleep(0.2)
    if _wait_until_stopped(seconds):
        print("probe: first frame seen")
    else:
        print("probe: no frame in %d s" % seconds)
        stop()
    lldb.debugger.GetSelectedTarget().BreakpointDelete(first.GetID())
