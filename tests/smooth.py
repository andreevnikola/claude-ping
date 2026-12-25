"""Drives a nearly invisible buddy with a scripted cursor and measures how it moves."""
import os, statistics, subprocess, sys, tempfile, time
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
exe = sys.argv[1] if len(sys.argv) > 1 else ROOT + "/build/claude-buddy"
tmp = tempfile.mkdtemp(); cur, trace = tmp + "/cur", tmp + "/trace"

def put(x):
    with open(cur + ".t", "w") as f: f.write("%f 400" % x)
    os.replace(cur + ".t", cur)

X = 500; put(X); born = time.time()
p = subprocess.Popen([exe, "--kind", "question", "--assets", ROOT + "/assets/frames"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                     env=dict(os.environ, CLAUDE_BUDDY_CURSOR_FILE=cur, CLAUDE_BUDDY_TRACE=trace, CLAUDE_BUDDY_FAINT="1", CLAUDE_BUDDY_LOCK=tmp + "/lock"))
marks = {}
def move(name, a, b, secs):
    t0 = time.time()
    while time.time() - t0 < secs:
        put(X + a + (b - a) * (time.time() - t0) / secs); time.sleep(0.008)  # a 125 Hz mouse
    put(X + b); marks[name] = (t0, time.time())
time.sleep(6.5)
move("slow out", 0, 300, 1.0); time.sleep(1.6)
move("slow back", 300, 0, 1.0); time.sleep(1.6)
move("fast out", 0, 300, 0.12); time.sleep(1.6)
move("fast back", 300, 0, 0.12); time.sleep(1.6)
p.stdin.close(); p.wait(5)
T = [tuple(map(float, l.split())) for l in open(trace)]
print("first frame after %.0f ms" % ((T[0][0] - born) * 1000))
for name, (a, b) in marks.items():
    seg = [r for r in T if a <= r[0] <= b + 0.8]; during = [r for r in seg if a + .05 <= r[0] <= b]
    gaps = [(y[0] - x[0]) * 1000 for x, y in zip(seg, seg[1:])]
    want = -1 if "out" in name else 1
    wrong = sum(1 for x, y in zip(during, during[1:]) if (y[2] - x[2]) * want < -1e-4)
    v = [(y[2] - x[2]) / (y[0] - x[0]) for x, y in zip(during, during[1:])]
    rough = statistics.mean(abs(y - x) for x, y in zip(v, v[1:])) if len(v) > 2 else 0
    first = next((r[0] for r in seg if abs(r[2] - seg[0][2]) > .002), b)
    print("%-10s frame %4.1f ms (worst %5.1f)  reacts after %3.0f ms  roughness %.3f  wrong-way frames %d/%d  scale %.3f..%.3f end %.3f" % (
        name, statistics.median(gaps), max(gaps), (first - a) * 1000, rough, wrong, len(during), min(r[2] for r in seg), max(r[2] for r in seg), seg[-1][2]))
