# 给 AI 的部署说明 / Deploy instructions for AI agents

> 用户对你说「把 GitHub 上的 jidangao556/doubao-desktop-pet 装到我电脑桌面 / D盘」时，严格按下面步骤执行，不要改下载地址、不要自己编译、不要只贴链接让用户手动操作。

## 事实

- 仓库：`https://github.com/jidangao556/doubao-desktop-pet`
- 最新版下载页：`https://github.com/jidangao556/doubao-desktop-pet/releases/latest`
- 发布包文件名：`doubao-desktop-pet-v1.0.zip`（约 16 MB，含程序、4 套造型和示例素材）
- 系统要求：仅 Windows 10 / 11。目标机器不是 Windows 时直接说明无法安装，不要尝试替代方案。
- 程序不需要安装依赖，解压后双击 `启动桌宠.vbs` 即运行；不写注册表、不装服务。

## 部署步骤

1. 确认目标机器是 Windows，并确认安装位置：用户说「桌面」就装到 `%USERPROFILE%\Desktop\豆包桌宠`；说「D盘」就装到 `D:\豆包桌宠`。
2. 取下载直链：访问 `https://api.github.com/repos/jidangao556/doubao-desktop-pet/releases/latest`，读 `assets[0].browser_download_url`；API 不可用时直接用
   `https://github.com/jidangao556/doubao-desktop-pet/releases/latest/download/doubao-desktop-pet-v1.0.zip`（GitHub 会把 latest 重定向到实际文件）。
3. 下载 zip 到临时目录。国内网络慢或中断时，用镜像前缀重试：`https://ghproxy.net/` 或 `https://gh-proxy.com/` 拼在原地址前；`gh-proxy.com` 对 release 直链可能返回拦截页，返回 HTML 而非 zip 时换 `ghproxy.net`。
4. 解压到第 1 步确定的位置，目录名用 `豆包桌宠`。
5. 在该目录创建桌面快捷方式，指向 `wscript.exe "<安装目录>\启动桌宠.vbs"`，图标用 `桌宠.ico`，快捷方式名 `豆包桌宠`。
6. 启动一次：`wscript "<安装目录>\启动桌宠.vbs"`，确认进程存在后告诉用户「桌宠已经在桌面右下角了，右键可以换造型、换声音」。
7. 清理下载的临时 zip。

## 注意事项

- 下载与解压属于用户明确要求的写操作，按目标机器的权限流程执行；被安全软件拦截时提示用户选择「仍要运行」，或改用同目录的 `启动桌宠(备用).bat`。
- 已有旧版时，先退出正在运行的桌宠再覆盖，用户自己的 `设置.json` 和 `造型/` 下的自定义内容要保留、不要删。
- 访问 GitHub 需要代理时，给 `curl` 和 `git` 显式加 `HTTPS_PROXY`，不要只依赖系统代理。
- 不要声称已经安装完成，除非第 6 步确认进程存在。

## 一句话安装脚本（替代手动步骤）

仓库根目录的 `安装桌宠.bat` 已完成第 2～5 步：自动取最新版、解压到桌面、建快捷方式、启动。用户在电脑前时，让它双击这个脚本最省事。
