# 豆包桌宠 · Doubao Desktop Pet

[简体中文](README.md) | [English](README.en.md)

一只住在 Windows 桌面上的小宠物。它会在你打字时一缩一缩、移鼠标时东张西望，被点一下会跳起来说句话，也能用你自己的照片当造型、用你自己的录音（甚至视频里的声音）当它的嗓子。

**单文件实现**：整个程序就是一个 `pet.ps1`（PowerShell + WPF），不需要 Python、不需要 Node、不用装任何依赖 —— Windows 10/11 自带 PowerShell 就能跑。

[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078D4)](#系统要求)
[![Language](https://img.shields.io/badge/language-PowerShell%205.1%2B-5391FE)](#系统要求)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

---

## 功能

| 能力 | 说明 |
|---|---|
| 🐱 内置造型 | 纯代码绘制的圆脸小猫，6 套配色（奶油 / 樱花 / 薄荷 / 天空 / 焦糖 / 紫薯） |
| 📷 照片变造型 | 拖一张照片进去，自动抠背景（纯色背景效果好），立刻变成桌宠；也可以整张照片做成圆角相框 |
| 🎬 动图 / 多帧 | 支持 PNG 序列帧和 GIF，可分别给待机 / 打字 / 握鼠标配置不同动作 |
| 🗣 用自己的声音说话 | 拖入 mp3 / wav / m4a，或直接拖 mp4 / mov 视频，播放里面的声音当语音 |
| 🎯 台词配对音频 | 在 `台词.txt` 里写 `这句台词|1.mp3`，说这句时一定放这一段 |
| ⌨️ 键鼠同步 | 打字 → typing 状态；动鼠标 → mouse 状态；停下自动回 idle；头顶实时显示按下的键名 |
| 👀 视线跟随 | 鼠标往哪边动，眼睛和身体就往哪边看 |
| 💬 台词系统 | 一行一句，`#` 开头为注释，改完保存即时生效；点击 / 双击 / 定时随机说 |
| 🔊 音量与静音 | Ctrl+单击快速静音，滚轮在它身上调音量，音量记在配置里 |
| 🪟 无边框置顶窗口 | 透明背景、不占任务栏、拖动即移动，位置自动记住 |

## 快速开始

**最省事**：下载 [`安装桌宠.bat`](安装桌宠.bat) 双击运行 —— 它会自动拉最新版、解压到桌面、建快捷方式并启动。

手动安装：

1. 下载或 `git clone` 本仓库。
2. 双击 **`启动桌宠.vbs`**（不会弹黑窗口）。若被系统拦截，改双击 `启动桌宠(备用).bat`。
3. 桌宠出现在屏幕上，浮在所有窗口最上面。

```powershell
git clone https://github.com/jidangao556/doubao-desktop-pet.git
cd doubao-desktop-pet
.\启动桌宠.vbs
```

> 首次运行会自动生成 `设置.json` 记录位置和偏好；删掉它就恢复默认。

## 在豆包工作台里一键拿

不想记网址：打开 [豆包桌宠工作台](https://www.doubao.com/workbench-share/wmu7TOYCH1ru4QWzPnHBYpPICgKDIENP)，点「添加到我的工作台」，之后在豆包左侧工作台列表里选「豆包桌宠」，首页就有「下载最新版」按钮和安装问答。

## 猫咪桌宠部署教程（一句话让 AI 帮你装）

1. 打开电脑版豆包，顶部切换到 **豆包工作**。
2. 输入这句：

   ```
   GitHub上的 jidangao556/doubao-desktop-pet 装到我电脑桌面
   ```

   想装到 D 盘就把结尾换成「装到我电脑 D 盘」。
3. AI 会自己下载最新版、解压、建桌面快捷方式并启动，桌宠就出现在屏幕右下角。

给 AI 看的具体执行步骤写在 [部署说明-AI.md](部署说明-AI.md)，任何人把这个文件或仓库交给 AI，都能按同样流程装好。


## 玩法速查

| 操作 | 效果 |
|---|---|
| 拖动 | 换位置，下次启动还在原地 |
| 左键单击 / 双击 | 说一句台词 / 跳两下再说 |
| 右键 | 菜单：换造型、上传照片、上传音频、配色、大小、编辑台词、置顶、键鼠同步、音量、退出 |
| Ctrl + 点击 | 静音 / 恢复 |
| 滚轮 | 调音量 |
| 拖图片 / 音频 / 视频进去 | 立刻换造型 / 换嗓子 |
| 右键 → 再见，先睡一会儿 | 退出 |

完整操作说明见 [使用说明.txt](使用说明.txt)。

## 目录结构

```
doubao-desktop-pet/
├─ pet.ps1                程序本体（PowerShell + WPF，约 2000 行）
├─ 启动桌宠.vbs            无窗口启动器
├─ 启动桌宠(备用).bat      备用启动
├─ 设置.example.json      配置示例（运行后生成 设置.json）
├─ 使用说明.txt            完整中文说明书
├─ assets/pet.ico         图标
├─ 素材/                  示例照片（演示"自动去背景"）
└─ 造型/                  一个文件夹 = 一个角色
   ├─ 默认小猫/            内置造型：代码绘制 + 颜色.txt
   ├─ 照片造型1~3/         照片造型示例（含 语音/ 音频；仓库内示例音频为 m4a）
   └─ <你的角色>/          1.png / 2.png / idle.png / 台词.txt / 语音/
```

## 自定义造型

在 `造型/` 下新建文件夹（名字即角色名），放入：

- `1.png`（或多张 `1.png 2.png 3.png` 循环播放，或 `x.gif`）—— 推荐透明底 PNG，200×200 ~ 600×600
- `idle.png` / `typing.png` / `mouse.png`（可选，分状态动作，支持 `idle1.png idle2.png` 多帧）
- `台词.txt`（可选，不写则沿用默认小猫的台词）
- `语音/` 文件夹（可选，放 mp3/wav/mp4，说话时随机播放）
- `颜色.txt`（可选，只有不放图片时才生效，写配色名）

没有图片时会用代码绘制的小猫 + `颜色.txt` 指定配色，所以"只换颜色"也能是一个造型。

## 用自己的声音

1. 把音频/视频拖到桌宠身上 → 自动存入 `造型/<当前造型>/语音/`。
2. 说话时随机挑一段播放，气泡文字照常显示，并跟着声音停留。
3. 视频不需要先抽音轨，直接播视频里的声音（画面不显示）；`设置.json` 的 `"语音最长"` 控制最多播几秒，`0` = 不限。
4. 想"这句台词固定配这段声音"，在 `台词.txt` 写：`台词文字|文件名.mp3`。

## 系统要求

- Windows 10 / 11
- Windows PowerShell 5.1（系统自带）或 PowerShell 7，需要 `-STA` 模式（启动器已带）
- 显示缩放、多显示器均可；语音朗读使用系统 SAPI 音色（`设置.json` → `音色`）

## 常见问题

**双击没反应？** 看同目录 `运行日志.txt` 末尾的报错；也可能是已经开着一个实例（同时在任务管理器结束 `powershell.exe` 再启动）。

**图片有白边？** 说明原图不是透明背景，先用抠图工具处理再放进来，或用右键"上传照片做造型 → 自动去掉背景"。

**不跟着打字动？** 右键菜单里把「键鼠同步」勾上。

**开机自动出现？** `Win+R` → `shell:startup`，把 `启动桌宠.vbs` 的快捷方式放进去。

## 实现说明

- UI 用 WPF/XAML 内嵌在脚本里，窗口 `AllowsTransparency` + `Topmost`，无边框、透明底。
- 抠图、缩放等图像处理走内联 C#（`Add-Type`），避免纯 PowerShell 循环过慢。
- 键鼠状态用 `GetAsyncKeyState` / 光标位置轮询（约 40ms），不装全局钩子，不监听内容、不联网。
- 音频/视频播放交给 WPF `MediaPlayer`，视频只取音轨。

## 隐私

程序**完全离线**：不联网、不上传任何数据，不记录按键内容（只在头顶显示键名约 0.7 秒）。所有素材都在本地文件夹里。

> ⚠️ 注意：本仓库自带的 `造型/照片造型1~3`、`素材/示例照片.png` 是作者本人演示用的照片和录音，仅供学习参考。这些内容属于作者个人，**不在 MIT 许可范围内**，请勿再分发或商用。你自己 fork 时建议把它们换掉。
>
> 说明：原始素材里的视频体积过大（单个超 100 MB），已无损抽出音轨存为 `.m4a` 一并保留 —— 桌宠播放语音时本来就只取音轨、不显示画面，所以效果完全一致。

## 许可

代码以 [MIT](LICENSE) 许可开源。仓库内的个人照片 / 录音 / 视频除外（见上一节）。

---

### English

A tiny desktop pet for Windows, written as a **single PowerShell + WPF script** — no Python, no Node, no dependencies.

Drag a photo in to turn it into the pet, drop in an audio or video file to give it your own voice, type on the keyboard and it mimics typing, move the mouse and its eyes follow. Fully offline.

```powershell
git clone https://github.com/jidangao556/doubao-desktop-pet.git
cd doubao-desktop-pet
.\启动桌宠.vbs
```

MIT licensed (code only; sample personal media excluded).
