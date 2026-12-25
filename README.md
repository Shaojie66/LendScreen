<!-- README_SYNC: source=working-tree; updated=2026-12-25 -->

简体中文 · [English](./README_EN.md)

# Lend Screen

**用一根雷雳线，把另一台 Mac 的屏幕变成这台 Mac 的扩展屏，iPad 随航可以同时开着。**

[![Platform](https://img.shields.io/badge/platform-macOS-blue?style=flat)](./project.yml)
[![Status](https://img.shields.io/badge/status-experimental-yellow?style=flat)](#limits)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat)](./LICENSE)

我换了新 MacBook，旧的那台还要继续处理任务，它的屏幕我却用不上。我平常工作，一块屏幕又不够。iPad 可以用随航当副屏，但随航没法同时带两台设备；换成用隔空播放去连旧 Mac，在我的设备上，它一连上，随航就断开。所以我写了这个软件。

要用它，你得有两台 Apple 芯片的 Mac、一根雷雳或 USB4 线，还要会用 Xcode 自己编译和签名。现在没有安装包。项目最近改过名字，改名后的版本还没有在两台真机上连过，下面写的效果来自改名前的版本。

<p align="center">
  <img src="./docs/images/three-screens.zh.gif" width="640" alt="新 MacBook 在前面写代码，旧 MacBook 通过 Lend Screen 当有线副屏，iPad 用随航当另一块副屏，三块屏同时亮着">
  <br>
  <sub>三维渲染示意，不是实机录屏。画面里的任务和进度也是示意。实际连上后，旧 MacBook 自己的窗口会被全屏画面盖住，任务在后面继续跑。</sub>
</p>

下面把你平常工作的那台叫主力 Mac，把借出屏幕的那台叫副 Mac。连上以后，主力 Mac 会多出一块屏幕，窗口可以直接拖过去，软件和文件都还在主力 Mac 上。副 Mac 只负责把画面全屏显示出来，它自己的任务在后面照常跑。你也可以用副 Mac 的键盘和触控板操作这块屏。线拔掉约 3 秒后，这块屏会收起来，窗口回到主屏；重新插上会自动接回。

<a id="fit"></a>

## 适合你吗

下面四样都有，再往下看。缺一样，现在就用不了。

| 需要什么 | 具体要求 |
| --- | --- |
| 两台 Mac | 两台都要是 Apple 芯片，Intel 的不行。工程最低支持 macOS 14.0，但没有在 14 上测过。我只实测过一组：M4 Max MacBook Pro 当主力 Mac，系统是 macOS 26.6.2 和 27.2.1；15 英寸 M3 MacBook Air 当副 Mac，有记录的系统是 macOS 26.3.1。别的机型和系统版本没有验证 |
| 一根线 | 雷雳或 USB4 线，直接连两台 Mac。只能充电的 USB-C 线不行，走 Wi-Fi 也不行 |
| 编译工具 | Xcode，以及用来生成 Xcode 工程的命令行工具 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。只要主力 Mac 装，编译出两个 App，把其中的 Receiver 传给副 Mac |
| 签名证书 | Xcode 里有 Apple Development 证书，并且知道自己的 Team ID，在哪里看写在快速开始第 2 步 |

iPad 不是必需的。只有两台 Mac，也能当两块屏用。

四样都有的话，第一步是在主力 Mac 上装好 Xcode 和 XcodeGen，从[快速开始](#quick-start)照着做。

<a id="limits"></a>

## 用之前要知道的限制

这是一个实验性项目，我按自己的设备做的，下面这些现在都还是这样：

- **改名后的版本还没在真机上连过。** 编译和测试都通过了，但还没有在两台 Mac 之间实际连接。这份文档里的实测，用的都是改名前的版本。
- **用了 Apple 没有公开的接口。** 虚拟屏幕靠 `CGVirtualDisplay` 创建，macOS 更新后可能失效，也不会上架 App Store。
- **传输没有加密，也不验证对方身份。** Sender 只在雷雳网桥上监听和广播，Wi-Fi、有线网、VPN 上的设备连不上；Receiver 也只走雷雳网桥。但只要能把线插到这台 Mac 上，那台机器就能连，能看到扩展屏的画面，也能送键鼠操作过来。反过来也一样：副 Mac 插到别的机器上，如果那台机器冒充 Sender，Receiver 会自动连上，并把你在副 Mac 上的键鼠操作发过去。两台 Mac 都请只连信得过的机器。只走雷雳网桥这个限制在一台 Mac 上测过，还没有在两台真机上连过。
- **只支持一台副 Mac。** 再连一台，会顶掉前一台。
- **不传声音。** 只传画面和键鼠操作。
- **分辨率固定。** 画面是 2880×1864 像素、60 Hz，按 15 英寸 MacBook Air 定的。副 Mac 的系统缩放如果不同，文字可能会略软。
- **键鼠有范围。** `⌘Tab`、`⌘Space` 这类系统快捷键会先被副 Mac 自己处理，缩放、旋转和三指手势不转发，触控板也移不到主力 Mac 的其他屏幕上。
- **随航重连后可能显示错画面。** 软件里有恢复流程，但没有根治，见[随航画面不对时](#sidecar)。

<a id="quick-start"></a>

## 快速开始

软件分两个：Sender 装在主力 Mac 上，负责发画面；Receiver 装在副 Mac 上，负责显示。如果你用过改名前的版本，请先看[换机说明](./docs/rename-to-lend-screen.md)，两台要一起换。

### 1. 准备工具（主力 Mac）

装好 Xcode 和 XcodeGen，在 Xcode 的 Settings → Accounts 里登录，点 Manage Certificates，没有 Apple Development 证书就加一张。然后在终端里运行：

```sh
xcodebuild -version
xcodegen --version
```

**应该看到**：两条命令都打印出版本号。

### 2. 下载源码，填 Team ID（主力 Mac）

```sh
git clone https://github.com/Shaojie66/LendScreen.git
cd LendScreen
cp -n Config/Local.xcconfig.example Config/Local.xcconfig
```

打开 `Config/Local.xcconfig`，把 `YOUR_TEAM_ID` 换成你自己的 Team ID。它是钥匙串里那张 Apple Development 证书的“组织单位”。这个文件不会被 git 提交。

**应该看到**：`Config/Local.xcconfig` 里的 `DEVELOPMENT_TEAM` 后面是你的 Team ID。

### 3. 编译两个 App（主力 Mac）

还在刚才的 `LendScreen` 目录里：

```sh
xcodegen generate
xcodebuild -project LendScreen.xcodeproj -scheme Sender -configuration Release -derivedDataPath build build
xcodebuild -project LendScreen.xcodeproj -scheme Receiver -configuration Release -derivedDataPath build build
```

**应该看到**：后两条命令都以 `** BUILD SUCCEEDED **` 结尾，`build/Build/Products/Release/` 里有 `LendScreenSender.app` 和 `LendScreenReceiver.app`。

### 4. 放到两台 Mac 上

在主力 Mac 上，把 `LendScreenSender.app` 拖进「应用程序」。以后别挪位置，登录时启动和系统权限都认这个地方。再用隔空投送把 `LendScreenReceiver.app` 发给副 Mac，在副 Mac 上也拖进「应用程序」。以后更新，先退出旧版再覆盖，两台都一样。

**应该看到**：两台 Mac 的「应用程序」里各有一个 App。

### 5. 接线，打开 Sender（主力 Mac）

用线把两台 Mac 连起来，在「系统设置 → 网络」里确认雷雳网桥已经连接。然后打开 `LendScreenSender.app`。如果系统拦住它，去「系统设置 → 隐私与安全性」点「仍要打开」。系统问能不能访问本地网络时，选允许。

**应该看到**：菜单栏多了一个两块屏幕的图标，控制面板上写着「等待 Air 连接」。界面里的 Air 指副 Mac，Pro 指主力 Mac。

### 6. 打开 Receiver，给权限（先副 Mac，再主力 Mac）

在副 Mac 上打开 `LendScreenReceiver.app`，同样允许本地网络。它是隔空投送过来的，更容易被系统拦住，拦住时也到这台 Mac 的「系统设置 → 隐私与安全性」点「仍要打开」。它先是一个小窗口，会自己去找主力 Mac。

第一次连接时，主力 Mac 还需要屏幕录制权限。在主力 Mac 的「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」里打开 Lend Screen Sender，然后点控制面板底部的「退出」，再重新打开 Sender。想用副 Mac 的键盘和触控板，再到「隐私与安全性 → 辅助功能」里打开 Lend Screen Sender。

**应该看到**：副 Mac 自动进入全屏，主力 Mac 的「系统设置 → 显示器」里多了一块叫 Lend Screen 的屏幕。

### 7. 拖一个窗口过去（主力 Mac）

在「系统设置 → 显示器」里，把 Lend Screen 摆到和桌上一致的位置，再把一个窗口往那边拖。

**应该看到**：窗口出现在副 Mac 上，而且能操作。到这里就连好了。要三块屏，再接上 iPad 随航。

<a id="usage"></a>

## 日常使用

| 想做什么 | 怎么做 |
| --- | --- |
| 退出 Receiver | 在副 Mac 上按 `⌃⌥⌘Q`（Control + Option + Command + Q） |
| 看帧率和延迟 | 在副 Mac 上按 `⌃⌥⌘S` |
| 让彩色小字更清楚 | 在 Sender 控制面板的「高级与诊断」里打开「更清晰的彩色小字（4:4:4）」。默认关闭，打开后延迟和带宽会增加 |
| 不让副 Mac 的键鼠控制主力 Mac | 关掉 Sender 控制面板里的「使用 Air 的键盘和触控板」，或 Receiver 菜单里的「用本机键盘和触控板操作 Pro」。两边默认都开 |
| 登录后自动打开 | Sender 控制面板里的「登录时启动」，和 Receiver 菜单里的「登录时自动打开」，要分别打开。默认都关 |

要改 Receiver 菜单里的设置，先拔线，约 3 秒后它会退回小窗口，菜单就能用了。改完插回去，会自动恢复全屏。

### 连不上时先看这里

| 现象 | 先检查 |
| --- | --- |
| Receiver 一直在找 | 雷雳网桥有没有连上，线是不是雷雳或 USB4，两台 Mac 是不是都允许了本地网络。连着同一个 Wi-Fi 没有用 |
| 连上了但没有画面 | 主力 Mac 有没有给 Sender 屏幕录制权限，给完有没有重新打开 |
| 有画面，键鼠没反应 | 两边的键鼠开关，以及主力 Mac 的辅助功能权限 |
| 文字发软 | 主力 Mac 的「显示器」里，Lend Screen 是不是 1440×932；再看副 Mac 的显示缩放。只有彩色小字发软的话，试试 4:4:4 |

<a id="sidecar"></a>

### 随航画面不对时

虚拟屏或随航重新连接以后，iPad 和副 Mac 可能显示同一块屏的内容。这时在 Sender 控制面板点「恢复显示连接…」，勾选确认当前的屏幕，选一种方式，再点「开始恢复」。默认是手动，你按提示断开 iPad 随航，再重新连上；也可以选「自动重连 iPad（实验）」，由 Sender 来断开和重连。之后它会重建虚拟屏，你逐屏核对标记，没问题再确认。手动重连和由 Sender 来重连，在我的三屏组合上各通过了三轮故障恢复，其他情况还没有测完，见[恢复方案和验证记录](./docs/sidecar-stream-mismatch-plan.md)。

## 实测表现

2026 年 12 月 12 日，我用改名前的版本，从 M4 Max MacBook Pro 传到 M3 MacBook Air，iPad 随航同时开着。32 秒的变色测试里，平均每秒收到 57.8 帧，从抓到画面到提交显示平均 8.24 毫秒，不含屏幕自己的刷新时间。同一天的另一次测试只有每秒 44–48 帧，当时随航也在线、画面正常，是在重启 Sender 之后、走恢复流程之前测的。两次环境不同，不能据此认定重连能提高帧率。测法和全部数据见[像素直传实测](./docs/raw-pixel-device-test.md)。

更早的压缩视频版本，在 2026 年 10 月 24 日用手机同时拍两块屏上的时钟，相差约 50 毫秒，误差约 ±16 毫秒，没有达到 33 毫秒以内的目标。见[跨机显示](./docs/M3-cross-machine.md)和[画质与拍照测量](./docs/M4-polish.md)。

## 工作原理

Sender 在主力 Mac 上创建一块虚拟屏幕，抓取它的画面，通过雷雳网桥发给 Receiver。默认直接传像素，不压缩；只有光标动了，或者画面只变了一小块，就只传那一部分。副 Mac 的键鼠操作沿同一条连接传回来。流程图、各种情况下怎么传和全部开发记录见[工作原理](./docs/how-it-works.md)。

想改代码，从 [Sender](./Sender/Sources/)、[Receiver](./Receiver/Sources/) 和两边共用的 [Shared](./Shared/) 看起。

## 许可与致谢

本项目采用 [MIT 许可证](./LICENSE) 开源，允许使用、修改、分发和商用，需保留版权声明及许可声明。

虚拟显示器的私有 API 声明参考了 [DeskPad](https://github.com/Stengo/DeskPad)，这份声明最早来自 [KhaosT/CGVirtualDisplay](https://github.com/KhaosT/CGVirtualDisplay)；随航的断开与重连参考了 [SidecarLauncher](https://github.com/Ocasio-J/SidecarLauncher)。它们的版权与许可说明保留在 [第三方声明](./THIRD_PARTY_NOTICES.md) 中。

Lend Screen 是独立的开源项目，与 Apple 无关联，未获其授权或认可。Mac、MacBook、iPad、AirPlay、Sidecar 是 Apple Inc. 的商标。

遇到问题或有建议，可以提 [Issue](https://github.com/Shaojie66/LendScreen/issues)，写上机型、系统版本、现象和去掉个人信息的统计数据。如果它帮你用上了另一台 Mac 的屏幕，欢迎点个 [Star](https://github.com/Shaojie66/LendScreen)。
