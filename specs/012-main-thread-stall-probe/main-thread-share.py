"""The app's share of the main thread's busy samples, from a `sample <pid> …` file (001 SC-016, SKY-37).

usage: python3 -I main-thread-share.py <sample.txt>

Reads the main thread's call graph only. A sample's own time is its count minus its children's; waits in
`mach_msg2_trap` under `__CFRunLoopServiceMachPort` are idle, everything else is busy. A busy sample is the
app's when a frame in the `swiftSky` image other than `main` is on its stack. Contract C6 passes the stall
half of 001 check 29 when the app's share is under 5%.
"""
import re
import sys

NODE = re.compile(r"^([ +!:|]*)(\d+) (.*)$")
APP = re.compile(r"\(in swiftSky\)")

rows, in_main = [], False
with open(sys.argv[1]) as f:
    for line in f:
        if re.match(r"^ +\d+ Thread_\S+: Main Thread", line):
            in_main = True
            continue
        if in_main and re.match(r"^ +\d+ Thread_", line):
            break
        m = NODE.match(line.rstrip("\n")) if in_main else None
        if m:
            rows.append((len(m.group(1)), int(m.group(2)), m.group(3)))
if not rows:
    sys.exit("no main-thread call graph found")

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

share = 100 * app / busy if busy else 0.0
print(f"idle {idle}  busy {busy}  app {app}  app share {share:.1f}%  -> {'PASS' if share < 5 else 'FAIL'} (< 5%)")
