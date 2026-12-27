# Flow Island · 灵境岛

刚截的图，点一下屏幕顶部就能找回。也能暂存文件、打开常用应用和开始专注计时。

A click-to-open desktop shelf for screenshots, files and focus sessions. No notch required. [English →](README.en.md)

**[点开灵境岛](https://qw7778821-lgtm.github.io/#flow-island)**　·　[Mac · Apple Silicon](https://github.com/qw7778821-lgtm/flow-island/releases/latest/download/Flow-Island-Mac-arm64.zip)　·　[Windows x64](https://github.com/qw7778821-lgtm/flow-island/releases/latest/download/FlowIsland.exe)

[![刚截的图，点一下屏幕顶部就能找回。也能暂存文件、打开常用应用和开始专注计时。](demo.gif)](https://qw7778821-lgtm.github.io/#flow-island)

## 第一次使用

1. 打开 [Releases](https://github.com/qw7778821-lgtm/flow-island/releases)，在最新版本的 **Assets** 里选择对应系统。两个 Source code 文件用于开发。
2. **Apple 芯片 Mac** 下载 `Flow-Island-Mac-arm64.zip`，解压，把 Flow Island 拖进「应用程序」并打开。想让岛单独悬浮，可在「系统设置 → 菜单栏 → 自动隐藏和显示菜单栏」选择「始终」。保留菜单栏则从菜单栏胶囊打开。
3. **Windows x64** 下载 `FlowIsland.exe` 并运行。应用自带 .NET 运行时，首次启动可能需要几秒。适用 Windows 11 和兼容的 Windows 10 版本（19041 及以后）。
4. 点击顶部胶囊。键盘可用 **Control + Option + 空格**（Mac）或 **Ctrl + Alt + 空格**（Windows）。右键收起的胶囊可退出。

个人开源构建，Mac 使用临时签名，未做 Apple 公证，Windows 未作商业签名。若系统发出警告，请核对发布来源和校验值，或选择自行构建。

## 一次试试这三件事

| 场景 | 操作 |
| --- | --- |
| 刚截的图想再用一次 | 让系统把截图保存成文件，打开「剪贴 → 截图」，点缩略图复制，或拖到目标窗口。 |
| 想把几份文件一起带走 | 把文件拖到岛上，切换窗口再拖出去。清空只移除暂存引用，原件留在原处。 |
| 还剩几分钟 | 在「专注」开始倒计时，收起后玻璃球显示剩余时间。 |

顶部外弧代表电量，扇形显示无线连接，底部圆点显示可获取的信号强度。双链环是根据系统的计费网络标记推断的热点提示，不能识别所有手机热点。

### 两个平台的差别

Mac 版提供本机菜单栏集成、输入法切换、音量和省电控制，完整版还可调用 [格式急救室](https://github.com/qw7778821-lgtm/format-firstaid) 的本地转换组件。更改当前供电模式时，macOS 会要求管理员授权。Windows 版通过系统设置管理网络和节电模式，支持媒体键、常用程序、文件拖放和截图历史，不含 Mac 专用的菜单栏整合与转换组件。

<details>
<summary>实际界面 · macOS</summary>

文件暂存和专注计时。截图来自使用虚构文件的 macOS 验证版本。

<img src="shelf.png" width="46%" alt="File shelf"> <img src="focus.png" width="46%" alt="Focus timer">

</details>

## Privacy

- 截图仅在本机内存暂存，最多 12 张、合计 80 MiB，单张上限 32 MiB。只接收运行期间新保存到系统截图目录的图片。Mac 可按系统提示允许访问该目录，Windows 使用系统 Screenshots 目录。仅复制到系统剪贴板、未保存为文件的截图不会自动导入。更换保存目录后请重启应用。
- 在「剪贴」中暂停截图暂存，或清空已有项目。退出清除内存中的历史。文字需手动点击暂存，请勿保存密码等敏感内容。
- No screenshot uploads, background screen recording, clipboard text polling or telemetry. New screenshot files stay in memory. Pause collection or clear the shelf at any time. The app keeps preferences such as pinned apps locally.

## Build

[Mac 构建与验证](macOS/) · [Windows 构建与验证](Windows/) · [自动测试](https://github.com/qw7778821-lgtm/flow-island/actions)

欢迎通过 [Issues](https://github.com/qw7778821-lgtm/flow-island/issues) 附上系统版本、缩放比例和复现步骤。请先遮挡截图中的私人内容。

[MIT](LICENSE) © 2026 QW. Independent project, unaffiliated with Apple or Microsoft.

如果你也把岛留在了桌面，欢迎点 Star。遇到显示问题，请附上系统版本和屏幕缩放比例。

---

[Veil · 隐墨](https://github.com/qw7778821-lgtm/veil-desktop)　·　[格式急救室 · Format First Aid](https://github.com/qw7778821-lgtm/format-firstaid)　·　[QW Studio](https://qw7778821-lgtm.github.io/)　·　[MIT](LICENSE)
