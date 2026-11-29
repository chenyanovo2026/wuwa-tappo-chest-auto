# Wuwa Tappo 宝箱自动领取

[![release](https://img.shields.io/github/v/release/chenyanovo2026/wuwa-tappo-chest-auto?label=release&color=orange)](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest) [![license](https://img.shields.io/badge/license-MIT-blue)](LICENSE) [![platform](https://img.shields.io/badge/platform-Windows-lightgrey)](#)

**中文** | [English](README.en.md)

> ### 🖱️ [下载 WuwaTappoChestAuto-Setup.exe](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest/download/WuwaTappoChestAuto-Setup.exe)
>
> **双击这个 exe，点「安装 / 更新」，就装好了** —— 不用解压、不用碰 .bat、不需要管理员权限。
> 它会装到 `%LOCALAPPDATA%\WuwaTappoChestAuto` 并写好开机自启；以后想卸载，再打开同一个 exe 点「卸载」。
>
> ⚠️ 这个 exe 没有数字签名，Windows 可能提示「Windows 已保护你的电脑」：点**更多信息 → 仍要运行**。
>
> 装的时候可以**自己选目录**（默认 `%LOCALAPPDATA%\WuwaTappoChestAuto`），也可以**切中 / 英文界面**；选择会被记住。
> 静默安装：`WuwaTappoChestAuto-Setup.exe /silent /dir:"D:\tools\WuwaTappoChestAuto" /lang:en`
>
> 偏好手动/便携：下载 [wuwa-tappo-chest-auto.zip](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest/download/wuwa-tappo-chest-auto.zip)，解压到固定目录后双击 `install.bat`。
>
> **直连连不上？**（`objects.githubusercontent.com` 在国内经常不通）走镜像：把 `gh-proxy.com/` 加在原地址前面
> <https://gh-proxy.com/https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest/download/WuwaTappoChestAuto-Setup.exe>
> 备选：把 `gh-proxy.com` 换成 `ghfast.top` 或 `ghproxy.net`。
>
> 其他入口：[仓库主页](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto) · [Release 页面（含更新日志）](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest) · [源码 zip](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/archive/refs/heads/main.zip) · [部署步骤](#从零部署第一次用的人看这里)

一个给桌面宠物 **Wuwa Tappo（鸣潮桌宠）** 用的小工具：宝箱冷却好了以后自动领取，不用手点。

A tiny Windows-only auto-clicker for the **Wuwa Tappo** desktop pet (Tauri 2 + WebView2): when the 30-minute chest cooldown expires, the chest is claimed automatically.

- 不需要管理员权限（UIA 可以操作提权窗口，这一点很关键，见下文）
- 不移动鼠标、不抢焦点、不弹窗，开着也不耽误你用电脑
- 单文件 PowerShell 脚本，几十行逻辑，随时可读可改

---

## ⚠️ 免责声明 / Disclaimer

- 本项目**非官方**，与库洛游戏（Kuro Games）及 Wuwa Tappo 的开发者无关。
- 「鸣潮」「Wuwa Tappo」及相关名称、图标、美术素材的版权归其权利人所有。**本仓库不包含任何游戏素材**，只有自动化脚本。
- 这是一个**模拟正常用户操作**的辅助工具。使用第三方工具可能违反相关服务条款，**风险自负**（包括但不限于账号风险）。作者不对任何后果负责。
- 仅供学习 Windows UI Automation 用法之参考。

---

## 原理 / How it works

Wuwa Tappo 是 Tauri 2 + WebView2 应用，宝箱 UI 完全由 DOM 渲染。关键结论有两条：

**1. 不能靠模拟鼠标点击（除非提权）**

桌宠由计划任务以 `RunLevel=Highest` 启动，也就是**以管理员权限常驻**。中等完整性级别的进程在提权窗口持有前台时会出现：

- `SetCursorPos()` 返回 `False`，`GetLastError() = 203 (ERROR_ACCESS_DENIED)`，光标纹丝不动
- `SendInput()` 返回成功但事件被 UIPI 静默丢弃
- `AttachThreadInput()` 跨完整性级别直接失败

所以"截图 + 找坐标 + 点鼠标"这条路在普通权限下走不通。

**2. UI Automation 能读也能按**

UIA 允许较低权限的客户端读取并 `Invoke` 高权限窗口的元素。把桌宠的 WebView2 无障碍树 dump 出来，宝箱处于三种状态之一：

| 状态 | DOM |
| --- | --- |
| 冷却中 | `Group.reward-anchor` 内是 `Image.reward-countdown`，元素的 **Name 就是剩余时间**（`12:34`） |
| **可领取** | 同一位置换成 `Button.reward-btn` |
| 领取后 | 弹出 `Image.chest-reward-popup … playing`，`reward-countdown` 重置为 `29:59` |

脚本每 8 秒用 `RawViewWalker` 手工遍历一次宠物窗口的原始树，发现「类名含 `reward`/`chest`/`treasure` 的 Button」就调用 `InvokePattern.Invoke()` 领取。

> 为什么手工遍历：`FindAll(Descendants, …)` 走的是 Control View，会把 `setting-switch`、`reward-btn` 这类元素过滤掉，返回 0 个结果；`TreeWalker.RawViewWalker` 才看得到。

---

## 环境要求 / Requirements

- Windows 10 / 11，PowerShell 5.1（系统自带，不用装任何东西）
- Wuwa Tappo 已安装并登录，桌宠能正常显示（本工具不负责启动它）
- **不需要管理员权限**

## 从零部署（第一次用的人看这里）

### 1. 确认前置条件

桌宠先跑起来，随便点一下桌宠本体，看到右边冒出倒计时气泡（`12:34` 这种）就说明它已经在工作、宝箱机制正常。

### 2. 下载并放到固定目录

```powershell
git clone https://github.com/chenyanovo2026/wuwa-tappo-chest-auto.git D:\tools\wuwa-tappo-chest-auto
```

不用 git 就点页面右上角 **Code → Download ZIP**，解压到一个**固定的目录**，例如 `D:\tools\wuwa-tappo-chest-auto`。

> ⚠️ 别留在「下载」文件夹或桌面临时目录里：开机自启记录的是这个路径，你搬走或删掉，自启就失效了。

### 3. 解除下载锁定（仅 ZIP 下载需要）

Windows 会给下载来的脚本打上「来自 Internet」标记，某些环境下会导致脚本不执行。右键 ZIP → **属性** → 勾选 **解除锁定** → 确定，**再**解压。已经解压了就进目录执行一次：

```powershell
Get-ChildItem -Recurse | Unblock-File
```

### 4. 安装（二选一）

**A. 最简单：双击 `install.bat`**

**B. 命令行：**

```powershell
cd D:\tools\wuwa-tappo-chest-auto
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

它做了三件事：把启动项写进 `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\WuwaTappoChestAuto.vbs`、停掉旧的实例、立刻在后台无窗口启动一份。以后每次登录 Windows 会自动起来，桌宠开没开都不影响（脚本自己会等）。

> 为什么不用「计划任务」：普通权限下 `schtasks /create` 会返回 `Access is denied`，而启动文件夹不需要任何权限，效果一样。

### 5. 验证

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\chest_auto.ps1 -Once
Get-Content .\chest_auto.log -Tail 5
```

看到 `IDLE no chest button` 就说明**能读到桌宠**、只是宝箱还在冷却（这是正常的）。然后什么都不用做，等冷却结束，最多 8 秒内日志会出现：

```
[2026-11-29 14:26:11] CLAIM via=uia cls=reward-btn center=2513,1272 attempt=1
```

### 6. 平时怎么用

- 完全不用管。想确认活着就看一眼日志的 `CLAIM` / `IDLE`。
- 停止并移除自启：双击 `uninstall.bat`（或 `install.ps1 -Uninstall`）。
- 只临时停一下：任务管理器结束掉那个 `powershell.exe`，或在目录里建一个 `stop.flag` 文件，下一轮循环会自己退出。
- 手动前台运行（不装自启）：`install.ps1 -Uninstall` 后用 `chest_auto.ps1` 直接跑，关窗口即停。

### 7. 装完不工作的排查顺序

| 现象 | 原因 / 处置 |
| --- | --- |
| 双击 `install.bat` 窗口一闪就没 | 用 PowerShell 手动执行 `install.ps1` 看报错；多半是解压不完整或路径带奇怪字符 |
| 装完自启没反应，目录里连 `chest_auto.log` 都不生成 | v1.0.0 的 bug：安装路径含中文或空格时，写进启动项的 VBS 是 ASCII 编码，路径会变成 `??`，启动项等于空转。升级到 v1.0.1，或把目录挪到纯英文路径后重装 |
| 日志 `PET_NOT_RUNNING` | 桌宠没开，或它换了进程名（`-ProcessName` 指定） |
| 日志 `PET_WINDOW_NOT_FOUND` | 桌宠在「游戏模式」被隐藏、或更新后窗口标题变了（`-WindowTitle` 指定） |
| 一直 `IDLE` 但宝箱明明可点 | 说明读不到无障碍树（版本大改），提 issue 并附日志 |
| `WARN countdown=00:0x ... no claim button` | class 名被改，脚本已用鼠标兜底；长期请提 issue |
| `HIDDEN pet is not shown ...` | 你把桌宠隐藏了（托盘菜单 / 快捷键 / 设置里「隐藏桌宠」）。隐藏后 WebView2 不再暴露界面元素，脚本按不到按钮，只能暂停；重新显示后日志出现 `VISIBLE ... resumed`，冷却中的宝箱不会丢，显示后会补领 |
| 被杀毒软件报毒 | 全是明文 PowerShell + 一个 VBS 启动器，可自行审阅；不放心就别用 |
| 换了一台电脑 / 换了 Windows 用户 | 每个用户各装一份（启动文件夹是每个用户独立的） |

## 参数 / Parameters

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `-IntervalSec` | `8` | 扫描间隔（秒） |
| `-LogPath` | `<脚本目录>\chest_auto.log` | 日志路径，超过 512 KB 自动轮转 |
| `-ProcessName` | `WuwaTappo` | 进程名（不带 .exe） |
| `-WindowClass` | `Tauri Window` | 桌宠顶层窗口类名 |
| `-WindowTitle` | `Wuwa Tappo` | 桌宠顶层窗口标题 |
| `-Once` | 关 | 只扫一轮就退出，便于验证 |

## 日志怎么读 / Reading the log

```
[2026-11-29 13:57:24] START interval=8s once=False pid=5352 match=(?i)(reward|chest|treasure)
[2026-11-29 14:26:11] CLAIM via=uia cls=reward-btn center=2513,1272 attempt=1
[2026-11-29 14:26:12] IDLE no chest button
```

| 行 | 含义 |
| --- | --- |
| `CLAIM via=uia` | 成功领取（服务端已确认） |
| `CLAIM via=click` | UIA 失败，退化到鼠标点击后成功 |
| `IDLE no chest button` | 每 5 分钟一条心跳，当前没有可领宝箱 |
| `HIDDEN pet is not shown ...` | 桌宠被隐藏，领取暂停（恢复显示后自动继续） |
| `WARN countdown=00:00 … no claim button` | 倒计时归零后连续三轮（约 24 秒）都没长出领取按钮：多半是 app 更新改了 class 名，此时才试一次鼠标兜底 |
| `PET_NOT_RUNNING` / `PET_WINDOW_NOT_FOUND` | 桌宠没开，或窗口被隐藏（如进入游戏模式） |

## 常见问题 / FAQ

**Q：桌宠更新了会失效吗？**
一般不会。脚本每轮都按「进程名 + 窗口类名 + 标题」重新找窗口，app 重启、PID 变化都能自动接上。真正的风险是前端改版把 `reward-btn` 这个 class 名改掉——所以匹配用的是「类名含 `reward`/`chest`/`treasure` 的按钮」这种宽松规则，并且倒计时到点却没按钮时会记 `WARN` 并尝试一次鼠标点击。

**Q：会不会被判定为外挂 / 封号？**
本工具只做一件事：在正常界面里按一个正常按钮，频率极低（每 30 分钟一次），不读写游戏内存、不注入进程、不改客户端文件。但第三方工具的风险无法由作者保证，请自行判断。

**Q：我不想看见它，但还要能领怎么办？——调透明度，别用「隐藏桌宠」**

这两件事在实现上完全不同，结果也完全相反：

| 做法 | 界面还在吗 | 还能自动领吗 |
|---|---|---|
| 右键托盘 → 隐藏桌宠 | ❌ 整个界面从无障碍树里摘掉 | ❌ 日志写 `HIDDEN`，暂停到重新显示 |
| 托盘 → 窗口透明度 → 25%（托盘最低档）/ 设置里「桌宠透明度调节」→ 0% | ✅ 只是渲染透明，元素都在 | ✅ 照常 |

实测：`windowOpacity` 设成 `0` 时，无障碍树仍是完整的 29 个节点（`pet-dock` / `chest-reward-popup-layer` / `pet-toolbar` 全在），领取消完全没有变化。所以想要"看不见但不漏领"，把透明度拉到 0% 就行。

注意两点：

- 透明只是看不见，**窗口还在**，鼠标点到底部那块区域仍会被桌宠接管（会冒出表情气泡）。嫌碍事可以再开「窗口穿透」——本工具走 UI Automation，不开鼠标，穿透之后照样能领。
- 隐藏期间冷却到点的宝箱**不会丢**：实测隐藏一段时间后重新显示，8 秒内把攒下的两个宝箱一起领了（日志连续两条 `CLAIM via=uia ... attempt=1`）。

**怎么一键切到 0%（托盘菜单里没有 0%）**

托盘那四个选项（25 / 50 / 75 / 100）是编译进桌宠 exe 的，外部改不了，所以想彻底看不见只能走设置面板。为此附了 `set-opacity.ps1`——它用 UI Automation 直接把设置面板里的滑杆设成任意值，全程不碰鼠标、不抢焦点、不需要管理员权限：

```powershell
# 0% 完全隐形
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1 -Percent 0
# 恢复显示
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1 -Percent 100
# 只读当前值
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1
# 在 0% 和 100% 之间来回切
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1 -Toggle
```

跑 `install.bat` / `install.ps1` 时会在**桌面**建一个「桌宠隐身开关」快捷方式（图标是桌宠本体），双击即 0% ↔ 100% 切换，不弹黑框。卸载时一起删掉。

输出形如 `opacity 0 -> 100`；退出码 `2` = 桌宠没在跑、`3` = 打不开设置面板、`4` = 找不到滑杆（通常是桌宠正处在「隐藏桌宠」状态，先按 F9 显示出来）。

**Q：为什么桌宠进「游戏模式」时不领？**
进入游戏模式或全屏检测生效时，桌宠会隐藏、宝箱 UI 也不渲染，此时日志是 `IDLE`/`PET_WINDOW_NOT_FOUND`。这是 app 的行为，不是脚本故障。可以在设置里关掉「全屏进入游戏模式」。

**Q：两个宝箱？**
桌宠左右各有一个 `reward-anchor`，冷却互相独立，脚本会各领各的。

**Q：多显示器 / 125% 缩放？**
UIA 返回的是物理像素坐标，不需要做 DPI 换算；坐标只是用来写日志和鼠标兜底，屏幕缩放不影响识别。

**Q：能不能不装 PowerShell 脚本、做成 exe？**
可以，用 `ps2exe` 之类打包，但没必要——脚本就是全部逻辑，方便你审阅。

## 已知限制 / Known limitations

- 只适用于 Windows（UIA + WebView2）
- 依赖 WebView2 暴露无障碍树；若某天开发者关闭了 accessibility 支持，UIA 会读不到任何元素（日志会一直是 `IDLE`），那是唯一一种"静默失效"
- class 名属于实现细节，大版本更新后可能需要更新匹配规则（改一个正则即可）

## 发版 / Releasing

版本号只有一个来源：`version.txt`。改完代码后：

```powershell
"1.0.1" | Set-Content version.txt   # 1. 定版本
.\release.ps1                       # 2. 打包 + 建 tag + 上传资产
git add version.txt; git commit -m "chore: release v1.0.1"; git push
```

`release.ps1` 每次上传两个内容相同的 zip：

| 资产 | 用途 |
| --- | --- |
| `wuwa-tappo-chest-auto.zip` | **无版本号**，README 所有下载链接都指向它，配合 `/releases/latest/download/` 永不过期 |
| `wuwa-tappo-chest-auto-v1.0.1.zip` | 带版本号，存档和老链接用 |

所以**发版时不需要改 README**，改一个 `version.txt` 就够了。README 顶部的 release 徽章也会跟着最新 tag 自动变。

## 许可证 / License

MIT，见 [LICENSE](LICENSE)。
