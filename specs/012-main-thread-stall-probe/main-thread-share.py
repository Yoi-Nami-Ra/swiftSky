"""The app's share of the main thread's busy samples, from a `sample <pid> …` file (001 SC-016, SKY-37).

usage: python3 -I main-thread-share.py <sample.txt>

Reads the main thread's call graph only, which `sample` heads either `Thread_N: Main Thread …` or
`Thread_N   DispatchQueue_1: com.apple.main-thread …`, and which can come in several blocks, one per queue.
A sample's own time is its count minus its children's; waits in `mach_msg2_trap` under
`__CFRunLoopServiceMachPort` are idle, everything else is busy. A busy sample is the app's when a frame in
the `swiftSky` image other than `main` is on its stack. Take the sample from the optimised instrumented
build: in Debug the app's code is in `swiftSky.debug.dylib` and would not be counted.

Exit status: 0 when the app's share is under 5% (contract C6 passes the stall half of 001 check 29), 1 when
it is not, 2 when the file cannot decide it (no main thread, no busy samples, or no `swiftSky` frame at all).
"""
import re
import sys

NODE = re.compile(r"^([ +!:|]*)(\d+) (.*)$")
THREAD = re.compile(r"^ +\d+ (Thread_\d+)")
MAIN = re.compile(r"^ +\d+ Thread_\d+(: Main Thread|\s+DispatchQueue_1: com\.apple\.main-thread)")
APP = re.compile(r"\(in swiftSky\)")
END = ("Total number in stack", "Sort by top of stack", "Binary Images")

if len(sys.argv) != 2:
    print("usage: python3 -I main-thread-share.py <sample.txt>", file=sys.stderr)
    sys.exit(2)

rows, main_id, in_main = [], None, False
with open(sys.argv[1]) as f:
    for line in f:
        if line.startswith(END):
            break
        thread = THREAD.match(line)
        if thread:
            if main_id is None and MAIN.match(line):
                main_id = thread.group(1)
            in_main = thread.group(1) == main_id
            continue
        m = NODE.match(line.rstrip("\n")) if in_main else None
        if m:
            rows.append((len(m.group(1)), int(m.group(2)), m.group(3)))
if not rows:
    print("no main-thread call graph found", file=sys.stderr)
    sys.exit(2)

idle = busy = app = 0
stack = []
for i, (depth, count, text) in enumerate(rows):
    while stack and stack[-1][0] >= depth:
        stack.pop()
    stack.append((depth, text))
    children, child_depth = 0, None
    for d, c, _ in rows[i + 1:]:
        if d <= depth:
            break
        child_depth = child_depth or d
        if d == child_depth:
            children += c
    own = count - children
    if own <= 0:
        continue
    frames = [t for _, t in stack]
    if "mach_msg2_trap" in text and any("__CFRunLoopServiceMachPort" in t for t in frames):
        idle += own
        continue
    busy += own
    if any(APP.search(t) and not t.startswith("main ") for t in frames):
        app += own

if busy == 0 or not any(APP.search(t) for _, _, t in rows):
    print(f"idle {idle}  busy {busy}  app {app}  -> cannot decide: no busy samples, or no swiftSky frame "
          "(wrong process, or a Debug build)", file=sys.stderr)
    sys.exit(2)

share = round(100 * app / busy, 1)
passed = share < 5
print(f"idle {idle}  busy {busy}  app {app}  app share {share:.1f}%  -> {'PASS' if passed else 'FAIL'} (< 5%)")
sys.exit(0 if passed else 1)
