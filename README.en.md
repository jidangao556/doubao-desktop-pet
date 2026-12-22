# Doubao Desktop Pet

**English** | [简体中文](README.md)

A tiny pet that lives on your Windows desktop. It crouches when you type, glances around when you move the mouse, hops and says something when you click it — and it can wear your own photo as its body, or speak with your own voice (even pulled straight out of a video).

**Single-file implementation**: the whole program is one `pet.ps1` (PowerShell + WPF). No Python, no Node, no installers — the PowerShell that ships with Windows 10/11 is all it needs.

[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078D4)](#requirements)
[![Language](https://img.shields.io/badge/language-PowerShell%205.1%2B-5391FE)](#requirements)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

---

## Features

| Capability | Details |
|---|---|
| 🐱 Built-in pet | A round-faced cat drawn entirely in code, 6 color palettes (cream / sakura / mint / sky / caramel / taro) |
| 📷 Photo as the pet | Drag a photo in — background is removed automatically (works best on clean backgrounds) — and it becomes your pet. You can also keep the whole photo as a rounded frame |
| 🎬 Frame animation | PNG sequences and GIFs; separate actions for idle / typing / mouse states |
| 🗣 Speak with your own voice | Drop in mp3 / wav / m4a, or a mp4 / mov video — audio track only |
| 🎯 Line-to-audio pairing | Write `this line|1.mp3` in `台词.txt` and that exact clip plays for that line |
| ⌨️ Keyboard & mouse sync | Typing → `typing` state; mouse movement → `mouse` state; idle when you stop. The key you pressed pops up above its head |
| 👀 Gaze following | Eyes and body turn toward wherever your cursor moves |
| 💬 Line system | One line per row, `#` for comments, edits take effect immediately; random lines on click, double-click and on a timer |
| 🔊 Volume & mute | `Ctrl`+click to mute, scroll wheel on the pet to change volume, remembered in config |
| 🪟 Borderless topmost window | Transparent background, no taskbar entry, drag to move, position remembered |

## Quick start

1. Clone the repo (or download the ZIP).
2. Double-click **`启动桌宠.vbs`** — it starts without a console window. If Windows blocks the `.vbs`, use `启动桌宠(备用).bat` instead.
3. The pet appears and floats above every other window.

```powershell
git clone https://github.com/jidangao556/doubao-desktop-pet.git
cd doubao-desktop-pet
.\启动桌宠.vbs
```

> A `设置.json` is created on first run to remember position and preferences. Delete it to reset everything.

## Controls

| Action | Result |
|---|---|
| Drag | Move it; position persists across restarts |
| Left click / double click | Say a random line / hop twice and say something |
| Right click | Menu: change pet, upload photo, upload audio, palette, size, edit lines, always-on-top, K/M sync, volume, quit |
| `Ctrl` + click | Mute / unmute |
| Scroll wheel | Volume |
| Drop an image / audio / video on it | Instantly change appearance / voice |
| Right click → "再见，先睡一会儿" | Quit |

The full (Chinese) manual lives in [使用说明.txt](使用说明.txt).

## Repository layout

```
doubao-desktop-pet/
├─ pet.ps1                The program (PowerShell + WPF, ~2000 lines)
├─ 启动桌宠.vbs            Windowless launcher
├─ 启动桌宠(备用).bat      Fallback launcher
├─ 设置.example.json      Config example (设置.json is generated at runtime)
├─ 使用说明.txt            Complete Chinese manual
├─ assets/pet.ico         Icon
├─ 素材/                  Sample photo (demonstrates auto background removal)
└─ 造型/                  One folder = one pet
   ├─ 默认小猫/            Built-in pet: code-drawn + 颜色.txt
   ├─ 照片造型1~3/         Sample photo pets (with 语音/ audio; audio shipped as m4a)
   └─ <your-pet>/         1.png / 2.png / idle.png / 台词.txt / 语音/
```

## Custom pets

Create a folder under `造型/` (the folder name is the pet's name) and put in it:

- `1.png` — or several frames `1.png 2.png 3.png` played in order, or `x.gif`
- `idle.png` / `typing.png` / `mouse.png` — optional per-state actions, also support multi-frame (`idle1.png idle2.png`)
- `台词.txt` — optional; falls back to the built-in cat's lines
- `语音/` — optional; mp3 / wav / mp4 files, one is picked at random when it speaks
- `颜色.txt` — optional, only used when there are no images; a palette name on the first line

Recommended: transparent PNG, 200×200 – 600×600, subject filling the frame. If a folder has no images, the code-drawn cat is used with the palette from `颜色.txt` — so "different color" alone can be a pet.

## Using your own voice

1. Drag audio or video onto the pet → it is stored in `造型/<current pet>/语音/`.
2. When it speaks, a random clip is played; the speech bubble stays as long as the clip does.
3. Video needs no pre-extraction — only the audio track is played (no picture). `"语音最长"` in `设置.json` caps playback length in seconds; `0` = unlimited.
4. To bind a specific line to a specific clip, write in `台词.txt`: `the line|filename.mp3`.

## Requirements

- Windows 10 / 11
- Windows PowerShell 5.1 (built in) or PowerShell 7, in `-STA` mode (the launcher already passes it)
- HiDPI and multi-monitor are fine; TTS uses installed SAPI voices (`音色` in `设置.json`)

## FAQ

**Double-click does nothing?** Check the end of `运行日志.txt`; or an instance may already be running (end `powershell.exe` in Task Manager and start again).

**White edges around the image?** The source image isn't transparent — remove the background first, or use right click → "上传照片做造型 → 自动去掉背景".

**It doesn't react to typing?** Right click and make sure "键鼠同步" is checked.

**Start automatically at login?** `Win+R` → `shell:startup`, put a shortcut to `启动桌宠.vbs` in that folder.

## How it works

- The UI is WPF/XAML embedded in the script; the window is `AllowsTransparency` + `Topmost`, borderless with a transparent background.
- Image work (background removal, scaling) is done in inline C# via `Add-Type` — plain PowerShell loops were too slow.
- Keyboard/mouse state is polled with `GetAsyncKeyState` and cursor position (~40 ms). No global hooks, no content capture, no network.
- Audio and video playback is delegated to the WPF `MediaPlayer`; video contributes its audio track only.

## Privacy

The program is **fully offline**: no network access, no telemetry, and it never records what you type (a pressed key is only shown above its head for ~0.7 s). All assets stay in the local folder.

> ⚠️ Note: `造型/照片造型1~3` and `素材/示例照片.png` are the author's own demo photos and recordings, included for reference only. They are personal content, **not covered by the MIT license** — please don't redistribute or use them commercially. Replace them when you fork.
>
> The original source videos were far too large (each over 100 MB), so their audio tracks were extracted losslessly into `.m4a` and kept — the pet only ever plays the audio track anyway, so behavior is identical.

## License

Code is released under the [MIT](LICENSE) license. Bundled personal photos / recordings are excluded (see above).
