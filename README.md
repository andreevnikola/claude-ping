<p align="center">
  <img src="assets/source/Buddy%20question%20loop.gif" width="150" alt="Buddy with a question" />
  <img src="assets/source/Buddy%20done%20loop.gif" width="150" alt="Buddy celebrating" />
</p>

<h1 align="center">claude-ping</h1>

<p align="center">
  <strong>know when your agent needs you</strong><br/>
  a satisfying little tamagotchi for true multitaskers
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-native-black?style=flat" alt="macOS native">
  <img src="https://img.shields.io/badge/tokens%20used-0-brightgreen?style=flat" alt="0 tokens used">
  <a href="https://github.com/andreevnikola/claude-ping/commits/main"><img src="https://img.shields.io/github/last-commit/andreevnikola/claude-ping?style=flat" alt="Last commit"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue?style=flat" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#before--after">Before / After</a> •
  <a href="#meet-the-buddies">Buddies</a> •
  <a href="#install">Install</a> •
  <a href="#when-it-pings">When it pings</a> •
  <a href="#commands">Commands</a> •
  <a href="#settings">Settings</a> •
  <a href="#faq">FAQ</a>
</p>

---

You give [Claude Code](https://code.claude.com/docs) a big task. You switch to something else. Twenty minutes later you check back, and it has been waiting since minute two:

> *"Should I go ahead?"*

**claude-ping** fixes that. When a session needs an answer or finishes a long job, a tiny creature pops up right next to your cursor. Click it and you're in the right chat. Ignore it and it waits, looking slightly worried. Walk away from your Mac and it calls you back with a sound.

<p align="center">
  <img src="docs/question.gif" width="640" alt="The buddy appears next to the cursor, shrinks as the cursor leaves, springs back, and poofs" />
</p>

<p align="center">
  <a href="https://youtu.be/ju1IOhCSM6s"><img src="docs/video.png" width="640" alt="Watch the claude-ping film on YouTube: an ashamed buddy next to a Buy button that is half blue, half green" /></a><br/>
  <sub>▶ <a href="https://youtu.be/ju1IOhCSM6s">Watch the film on YouTube</a> (1:38, sound on) · <a href="docs/claude-ping-vertical.mp4">vertical version</a> · <a href="docs/claude-ping-ad.mp4">20-second ad</a></sub>
</p>

## Before / After

| 😴 Without | 🐣 With claude-ping |
|---|---|
| Check the Claude window every few minutes, just in case | Keep working. It comes to you |
| Find a question that has been waiting for 20 minutes | A buddy at your cursor 10 seconds after it's asked |
| "Which of my five sessions was it?" | One click opens the right one |
| Notifications that slide away unseen | The buddy stays until you react |

**Same agent. Less babysitting.**

## Meet the buddies

| | Who | Shows up when |
|:-:|---|---|
| <img src="assets/source/Buddy%20question%20loop.gif" width="90" alt=""> | **The worrier** | Claude asks a question or needs your approval |
| <img src="assets/source/Buddy%20done%20loop.gif" width="90" alt=""> | **The cool one** | A long task is finished |

They're fun to play with, too:

- ✨ **Hover:** it hops, grows a little and gets excited
- 🖱️ **Left-click:** opens Claude on that exact session
- 👋 **Right-click:** go away, please
- 🪀 **Move your cursor away:** it shrinks on a spring. Move fast and it wobbles more
- 💨 **Move a third of the screen away:** *poof*

<p align="center">
  <img src="docs/done.gif" width="640" alt="The done buddy puts on sunglasses, bounces and poofs" />
</p>

## Why you'll like it

- **Zero tokens.** No model calls, and nothing is added to your conversations. It's a small script and a small Mac app.
- **Knows when to shut up.** Already looking at that session? Nothing happens. Quick back-and-forth? Nothing happens.
- **Made for many sessions.** Each one has its own timer. There is never more than one buddy on screen: they take turns, questions first.
- **Doesn't steal focus.** You can keep typing while it's there. Only the buddy itself takes clicks.
- **Polite at night.** The sound is off from 22:30 to 06:00, unless you're wearing headphones.
- **Private.** Everything happens on your Mac. Conversation text is never stored.
- **Nothing left running.** It starts when there's something to say, and quits when you've reacted.

## Install

You need a Mac, [Claude Code](https://code.claude.com/docs) and Apple's command line tools. If you don't have the tools yet:

```bash
xcode-select --install
```

Then:

```bash
git clone https://github.com/andreevnikola/claude-ping.git ~/claude-ping
~/claude-ping/install.sh
```

Say hello (with sound, unless your Mac is muted):

```bash
claude-ping demo
```

That's it. It works in every Claude Code session on your Mac, in the Claude desktop app and in the terminal. Sessions that are already open join in after your next prompt.

<details>
<summary><strong>What does the installer change?</strong></summary>

- Builds the buddy app from source on your Mac
- Puts the command in `~/.local/bin/claude-ping`
- Puts the art, sounds, app and a small event log in `~/.claude-ping`
- Adds hooks to `~/.claude/settings.json`, after saving a backup next to it. Your other settings and hooks are kept

</details>

<details>
<summary><strong>"command not found: claude-ping"?</strong></summary>

Add its folder to your PATH and open a new terminal:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
```

</details>

**Update:** `cd ~/claude-ping && git pull && ./install.sh`

**Uninstall:** `claude-ping uninstall` removes the hooks and tells you how to delete the files.

## When it pings

It only speaks up for real waits: a question more than **60 seconds** after your last prompt, or a task that took more than **10 minutes**. Then it builds up gently:

```
Claude asks a question      ──10 s──▶  🐣 buddy  ──▶  30 s  🔊 sound
Claude finishes a long task ──50 s──▶  😎 buddy  ──▶ 2 min  🔊 sound
```

Open the session, reply, or react to the buddy at any point and the rest is cancelled.

The sound plays a little louder than your current volume, then puts it back. If your Mac is muted, it stays silent.

## Commands

| Command | What it does |
|---|---|
| `claude-ping demo` | Meet both buddies, with their sounds |
| `claude-ping buddy` | The same, without sound |
| `claude-ping test` | Play both sounds |
| `claude-ping status` | Settings and recent events, including why it stayed quiet |
| `claude-ping mode buddy` | Buddy only, no sound |
| `claude-ping mode sound` | Sound only, no buddy |
| `claude-ping mode both` | Both (default) |
| `claude-ping off` / `on` | Take a break / come back |
| `claude-ping uninstall` | Remove the hooks |

## Settings

Put only what you want to change in `~/.claude-ping/config.json`:

```json
{
  "question_seconds": 60,
  "done_seconds": 600,
  "buddy_question_after": 10,
  "buddy_done_after": 50,
  "sound_question_after": 30,
  "sound_done_after": 120,
  "quiet_from": "22:30",
  "quiet_to": "06:00"
}
```

Want quicker pings? Lower `done_seconds`. No quiet hours? Set `quiet_from` to `null`.

**Your own sounds:** replace `question.mp3` and `done.mp3` in `~/.claude-ping`. Running the installer again restores the originals.

## FAQ

**Does it work with regular Claude chats?**
No, only Claude Code sessions. Regular chats have no hooks, so nothing can tell claude-ping that a reply is ready.

**Which macOS versions?**
Built and tested on macOS 26 with Apple silicon. Others may work but haven't been tested.

**Does it need special permissions?**
No. It doesn't ask for screen recording or accessibility access.

**I clicked and it didn't open the right chat.**
Opening a session, and knowing which one you're looking at, rely on undocumented parts of the Claude app, so an app update can break them. Please open an issue. For terminal sessions, a click brings your terminal to the front.

**Does it say "done" after every step of a plan?**
No. Only when Claude ends its turn, not for steps, tool calls or subagents. If Claude leaves commands running in the background, you may get one "done" when it pauses and one when everything has finished.

**Approvals feel a bit late?**
Claude Code reports a waiting approval after about 6 seconds. That's included in the 10.

## How it works

Claude Code [hooks](https://code.claude.com/docs/en/hooks) run a small Python script when you send a prompt, when Claude asks something and when it finishes. The script compares timestamps and, when it matters, starts the buddy, a single-file Swift app. That's all of it:

```
claude-ping         the script: hooks, timing, sound, commands
buddy/main.swift    the creature: window, spring, clicks, poof
tests/run.py        simulated sessions, about a minute
tests/real.py       the real buddy and sound player, almost invisible
tests/smooth.py     measures frame timing and the zoom
```

```bash
python3 tests/run.py                # the script
python3 tests/real.py               # the real app
build/claude-buddy --selftest       # the spring
```

## License

[MIT](LICENSE)

---

<p align="center">
  <sub>An independent project, not affiliated with or endorsed by Anthropic. Claude is a trademark of Anthropic.</sub>
</p>
