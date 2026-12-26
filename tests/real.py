"""Runs the real buddy app (almost invisible) and the real sound player (with a silent file)."""
import json, os, re, subprocess, sys, tempfile, threading, time, wave
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXE, ART = ROOT + "/build/claude-buddy", ROOT + "/assets/frames"
failed = 0

def check(name, ok, note=""):
    global failed
    failed += not ok
    print("PASS" if ok else "FAIL", name, note, flush=True)

class Place:
    """One screen with its own fake cursor and its own one-buddy lock."""
    def __init__(self):
        self.dir = tempfile.mkdtemp(); self.cur = self.dir + "/cur"; self.put(0)
        self.env = dict(os.environ, CLAUDE_BUDDY_CURSOR_FILE=self.cur, CLAUDE_BUDDY_FAINT="1", CLAUDE_BUDDY_LOCK=self.dir + "/lock")
    def put(self, x):
        with open(self.cur + ".t", "w") as f: f.write("%f 400" % (500 + x))
        os.replace(self.cur + ".t", self.cur)
    def start(self, kind="question"):
        return subprocess.Popen([EXE, "--kind", kind, "--assets", ART], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=self.env)

def words(p):
    p.wait(6); return p.stdout.read().split()

def app():
    a = Place(); ps = [a.start(k) for k in ("question", "done", "question", "done")]
    first = [p.stdout.readline().strip() for p in ps]
    check("four started at once: exactly one shows", sorted(first) == ["busy", "busy", "busy", "shown"], str(first))
    p = ps[first.index("shown")]
    late = a.start("done"); check("a later one is refused too", words(late) == ["busy"])
    t = time.time(); p.stdin.close(); w = words(p)
    check("closing during the entrance poofs quickly", w == ["closed"] and time.time() - t < 1.5, "%.2f s" % (time.time() - t))
    p = a.start("done"); check("free again for the next one", p.stdout.readline().strip() == "shown")
    p.kill(); p.wait(); p = a.start(); check("free again after a crash", p.stdout.readline().strip() == "shown")
    a.put(900); check("cursor jumps far away during the entrance", words(p) == ["away"])
    a.put(0); p = a.start(); p.stdout.readline()
    for i in range(12): a.put(300 if i % 2 else 0); time.sleep(.06)
    a.put(0); time.sleep(.5); check("shaking the cursor does not dismiss it", p.poll() is None)
    time.sleep(6); check("still there without any interaction", p.poll() is None)
    p.stdin.close(); p.wait(5)

def hover():
    """The question buddy sits up and left of the cursor: 10 px away, 74 x 130."""
    a = Place(); trace = a.dir + "/trace"; a.env["CLAUDE_BUDDY_TRACE"] = trace; p = a.start(); p.stdout.readline()
    def rows(t0, t1): return [r for r in (tuple(map(float, l.split())) for l in open(trace) if l.count(" ") == 3 and l.endswith("\n")) if t0 <= r[0] <= t1]
    def pace(R): return (R[-1][3] - R[0][3]) / (R[-1][0] - R[0][0])
    def put(x, y):
        with open(a.cur + ".t", "w") as f: f.write("%f %f" % (x, y))
        os.replace(a.cur + ".t", a.cur)
    time.sleep(6); calm = rows(time.time() - 1, time.time()); check("calm before hovering", abs(calm[-1][2] - 1) < .003 and abs(pace(calm) - 1) < .1, "pace %.2f" % pace(calm))
    t = time.time(); put(453, 475); time.sleep(2.5); R = rows(t, time.time()); end = rows(time.time() - 1, time.time())
    check("hover: hops, then stays a bit bigger", max(r[2] for r in R) > 1.15 and abs(end[-1][2] - 1.12) < .01, "top %.3f, rests at %.3f" % (max(r[2] for r in R), end[-1][2]))
    check("hover: the animation runs faster", 2 < pace(end) < 2.4, "pace %.2f" % pace(end))
    first = next((r[0] for r in R if r[2] > 1.01), t + 9); check("hover: reacts at once", first - t < .2, "%.0f ms" % ((first - t) * 1000))
    put(500, 400); time.sleep(2.5); end = rows(time.time() - 1, time.time())
    check("calms down again", abs(end[-1][2] - 1) < .005 and abs(pace(end) - 1) < .1, "scale %.3f, pace %.2f" % (end[-1][2], pace(end)))
    p.stdin.close(); check("and leaves normally", words(p) == ["closed"])

def session(name, place, home, react=None):
    """A question in a real hook run: buddy after 2 s, sound after 6 s."""
    os.makedirs(home + "/sessions", exist_ok=True)
    for f in ("claude-buddy", "frames"):
        if not os.path.lexists(home + "/" + f): os.symlink(EXE if f == "claude-buddy" else ART, home + "/" + f)
    with wave.open(home + "/s.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000); w.writeframes(bytes(96000))
    json.dump({"buddy_question_after": 2, "sound_question_after": 6, "sounds": {"question": "s.wav"}, "voice": None}, open(home + "/config.json", "w"))
    json.dump({"prompt": time.time() - 90, "app": "local_" + name, "terminal": ""}, open(home + "/sessions/%s.json" % name, "w"))
    env = dict(place.env, CLAUDE_PING_HOME=home, CLAUDE_PING_NOW="12:00", CLAUDE_PING_OUTPUT="speakers", CLAUDE_PING_APP_SESSIONS=home + "/none",
               CLAUDE_PING_FRONT_CMD="""echo '"CFBundleIdentifier"="com.apple.Safari"'""",
               CLAUDE_PING_VOLUME_CMD='echo "output volume:50, output muted:false"')
    env.pop("CLAUDE_PING_SAY_CMD", None)
    subprocess.run([ROOT + "/claude-ping", "hook"], env=env, text=True, input=json.dumps(
        {"session_id": name, "hook_event_name": "PreToolUse", "tool_name": "AskUserQuestion"}))

def lines(home): return [re.split(r"  +", l.strip()) for l in open(home + "/log")]
def secs(l): return sum(int(x) * m for x, m in zip(l[0].split()[1].split(":"), (3600, 60, 1)))

def audio_ignored():
    a = Place(); home = a.dir + "/h"; session("A", a, home); time.sleep(11)
    L = lines(home); got = [(l[2], l[4]) for l in L]
    ok = [g for g in got if g[0] in ("buddy", "sound")] == [("buddy", "shown: question"), ("sound", "played: question")]
    check("buddy ignored: the sound plays while it is visible", ok, str(got))
    if ok: check("at the right times", 1 <= secs(L[1]) - secs(L[0]) <= 4 and 5 <= secs(L[2]) - secs(L[0]) <= 8, "%d s, %d s" % (secs(L[1]) - secs(L[0]), secs(L[2]) - secs(L[0])))
    check("buddy still there after the sound", running(home) == 1)
    a.put(900); time.sleep(3); check("then leaves when you do", running(home) == 0 and lines(home)[-1][4] == "away")

def audio_reacted():
    a = Place(); home = a.dir + "/h"; session("A", a, home); time.sleep(4.2); a.put(900); time.sleep(5)
    got = [(l[2], l[4]) for l in lines(home)]
    check("reacted in time: no sound", ("buddy", "away") in got and not any(g[0] == "sound" for g in got), str(got))

def running(home): return len(subprocess.run(["pgrep", "-f", home + "/frames"], capture_output=True, text=True).stdout.split())

def two_sessions():
    a = Place(); home = a.dir + "/h"; session("A", a, home); session("B", a, home); most = 0; end = time.time() + 5
    while time.time() < end: most = max(most, running(home)); time.sleep(.1)
    check("two sessions ask together: one buddy at a time", most == 1, "most seen: %d" % most)
    a.put(900); time.sleep(.6); a.put(0); time.sleep(3)
    shown = [l[1] for l in lines(home) if l[4].startswith("shown")]
    check("then the other one gets its turn", sorted(shown) == ["A", "B"], str(shown))
    a.put(900)
    time.sleep(2.5); check("nothing left behind", running(home) == 0)

def demo():
    for label, volume, want in (("demo", "output volume:50, output muted:false", True), ("demo while muted", "output volume:50, output muted:true", False)):
        a = Place(); home = a.dir + "/h"; os.makedirs(home)
        os.symlink(EXE, home + "/claude-buddy"); os.symlink(ART, home + "/frames")
        with wave.open(home + "/s.wav", "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000); w.writeframes(bytes(96000))
        json.dump({"sounds": {"question": "s.wav", "done": "s.wav"}, "voice": None}, open(home + "/config.json", "w"))
        p = subprocess.Popen([ROOT + "/claude-ping", "demo", "question"], stdout=subprocess.PIPE, text=True, env=dict(
            a.env, CLAUDE_PING_HOME=home, CLAUDE_PING_NOW="03:00", CLAUDE_PING_OUTPUT="speakers", CLAUDE_PING_VOLUME_CMD='echo "%s"' % volume))
        time.sleep(4); a.put(900); out = p.communicate(timeout=8)[0]
        check(label + ": buddy" + (" with sound, also in quiet hours" if want else " only, and says why"),
              "-> away" in out and ("sound: played" in out) == want and ("no sound: muted" in out) != want, repr(out))

jobs = [threading.Thread(target=f) for f in (app, hover, audio_ignored, audio_reacted, two_sessions, demo)]
for j in jobs: j.start()
for j in jobs: j.join()
print("all passed" if not failed else "%d FAILED" % failed); sys.exit(bool(failed))
