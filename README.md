# Wuwa Tappo 宝箱自动领取 / Chest Auto-Claimer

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

- Windows 10 / 11，PowerShell 5.1（系统自带）
- Wuwa Tappo 正在运行（本工具不会启动它）
- 不需要管理员权限

## 快速开始 / Quick start

```powershell
# 1. 试跑一次，看日志有没有 IDLE / CLAIM
powershell -NoProfile -ExecutionPolicy Bypass -File .\chest_auto.ps1 -Once

# 2. 常驻运行（前台窗口，关掉就停）
powershell -NoProfile -ExecutionPolicy Bypass -File .\chest_auto.ps1

# 3. 或者后台 + 开机自启（推荐）
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

`install.ps1` 会把一个 VBScript 放进启动文件夹（`%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\WuwaTappoChestAuto.vbs`），登录后自动无窗口启动，**不使用 `schtasks`**（普通权限下 `schtasks /create` 会 `Access is denied`）。

停止 / 卸载自启：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall

# 只想停当前进程、保留自启：
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
  Where-Object { $_.CommandLine -like '*chest_auto.ps1*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

也可以随时在脚本目录创建 `stop.flag`，循环会在下一轮自行退出。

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
| `WARN countdown=00:04 … no claim button` | 倒计时到点了却没出现按钮：多半是 app 更新改了 class 名，脚本会先试一次鼠标兜底 |
| `PET_NOT_RUNNING` / `PET_WINDOW_NOT_FOUND` | 桌宠没开，或窗口被隐藏（如进入游戏模式） |

## 常见问题 / FAQ

**Q：桌宠更新了会失效吗？**
一般不会。脚本每轮都按「进程名 + 窗口类名 + 标题」重新找窗口，app 重启、PID 变化都能自动接上。真正的风险是前端改版把 `reward-btn` 这个 class 名改掉——所以匹配用的是「类名含 `reward`/`chest`/`treasure` 的按钮」这种宽松规则，并且倒计时到点却没按钮时会记 `WARN` 并尝试一次鼠标点击。

**Q：会不会被判定为外挂 / 封号？**
本工具只做一件事：在正常界面里按一个正常按钮，频率极低（每 30 分钟一次），不读写游戏内存、不注入进程、不改客户端文件。但第三方工具的风险无法由作者保证，请自行判断。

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

## 许可证 / License

MIT，见 [LICENSE](LICENSE)。
