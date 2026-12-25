<!-- README_SYNC: source=working-tree; updated=2026-12-25 -->

[简体中文](./README.md) · English

# Lend Screen

**Use another Mac's screen as a wired extended display for this one, with iPad Sidecar still connected.**

[![Platform](https://img.shields.io/badge/platform-macOS-blue?style=flat)](./project.yml)
[![Status](https://img.shields.io/badge/status-experimental-yellow?style=flat)](#limits)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat)](./LICENSE)

I got a new MacBook, but the old one still has work to do, and I had no way to use its screen. One screen isn't enough for my daily work. Sidecar turns my iPad into a second display, but it can't drive two devices at once, and on my machines connecting to the old Mac over AirPlay drops the Sidecar session. So I wrote this.

You need two Apple silicon Macs, a Thunderbolt or USB4 cable, and enough Xcode experience to build and sign the apps yourself. There is no installer. The project was recently renamed, and the renamed build has not been run between two real Macs yet; what follows describes the version before the rename.

<p align="center">
  <img src="./docs/images/three-screens.en.gif" width="640" alt="A new MacBook running a code editor, an old MacBook acting as a wired display through Lend Screen, and an iPad connected through Sidecar, all three lit at once">
  <br>
  <sub>3D rendering, not a screen recording. The task and its progress are illustrative. In real use, the full-screen picture covers the old MacBook's own windows while its task keeps running behind it.</sub>
</p>

From here on, the main Mac is the one you work on, and the second Mac is the one lending its screen. Once connected, the main Mac gains another display. Drag windows onto it; apps and files stay on the main Mac. The second Mac shows the picture full screen while its own work keeps running behind it, and you can use its keyboard and trackpad on that display. About 3 seconds after you unplug the cable, the display goes away and its windows return to the main screen. Plug back in and it reconnects by itself.

<a id="fit"></a>

## Is this for you?

You need all four of these. If one is missing, Lend Screen won't work for you today.

| What | Details |
| --- | --- |
| Two Macs | Both must be Apple silicon; Intel Macs won't work. The project's minimum is macOS 14.0, but it has not been tested on 14. I have only tested one pair: an M4 Max MacBook Pro as the main Mac, on macOS 26.6.2 and 27.2.1, and a 15-inch M3 MacBook Air as the second, with macOS 26.3.1 on record. Other models and macOS versions are unverified |
| A cable | Thunderbolt or USB4, connected directly between the Macs. A charge-only USB-C cable won't work, and neither will Wi-Fi |
| Build tools | Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen), a command-line tool that generates the Xcode project. Only the main Mac needs them; you build two apps there and send the one called Receiver to the second Mac |
| A signing certificate | An Apple Development certificate in Xcode, and your Team ID. Step 2 of the quick start says where to find it |

The iPad is optional. Two Macs on their own give you two screens.

If you have all four, start by installing Xcode and XcodeGen on the main Mac, then follow the [quick start](#quick-start).

<a id="limits"></a>

## Limitations

This is an experimental project built around my own hardware. As it stands:

- **The renamed build hasn't been run between two Macs yet.** It compiles and passes its tests, but no real connection has been made with it. Every measurement in these docs comes from the version before the rename.
- **It relies on a private Apple API.** The virtual display is created with `CGVirtualDisplay`. A macOS update could break it, and it won't be on the App Store.
- **Traffic is not encrypted, and the other end is not authenticated.** Sender listens and advertises only on Thunderbolt Bridge, so devices on Wi-Fi, a wired network or a VPN can't connect; Receiver uses only Thunderbolt Bridge too. But any machine that can be plugged into this Mac with the cable can connect, see the extended display, and send keyboard and trackpad input. It works the other way too: if the second Mac is plugged into another machine that impersonates Sender, Receiver connects to it automatically and sends it what you type and do on the trackpad. Plug either Mac only into machines you trust. The Thunderbolt-only restriction has been tested on a single Mac, not yet between two real ones.
- **Only one Mac can lend its screen at a time.** Connecting another replaces the current one.
- **No audio.** Only video and keyboard/trackpad input are sent.
- **Fixed resolution.** 2880×1864 pixels at 60 Hz, chosen for the 15-inch MacBook Air. If the second Mac uses different display scaling, text may look slightly soft.
- **Input has limits.** The second Mac handles system shortcuts such as `⌘Tab` and `⌘Space` itself. Pinch, rotate and three-finger gestures are not forwarded, and its trackpad can't reach the main Mac's other screens.
- **Sidecar may show the wrong picture after reconnecting.** There is a recovery flow, but the underlying problem is not fixed. See [When Sidecar shows the wrong screen](#sidecar).

<a id="quick-start"></a>

## Quick start

There are two apps: Sender runs on the main Mac and sends the picture; Receiver runs on the second Mac and shows it. If you used a build from before the rename, read the [migration notes](./docs/rename-to-lend-screen.md) (Chinese) first, because both Macs must be updated together.

The apps' interface is in Chinese. The labels you need are quoted below with translations.

### 1. Install the tools (main Mac)

Install Xcode and XcodeGen. In Xcode, sign in under Settings → Accounts, click Manage Certificates, and add an Apple Development certificate if you don't have one. Then run:

```sh
xcodebuild -version
xcodegen --version
```

**You should see** a version number from each command.

### 2. Get the source and set your Team ID (main Mac)

```sh
git clone https://github.com/Shaojie66/LendScreen.git
cd LendScreen
cp -n Config/Local.xcconfig.example Config/Local.xcconfig
```

Open `Config/Local.xcconfig` and replace `YOUR_TEAM_ID` with your own Team ID. It is the Organizational Unit of your Apple Development certificate in Keychain Access. Git ignores this file.

**You should see** your Team ID after `DEVELOPMENT_TEAM` in `Config/Local.xcconfig`.

### 3. Build both apps (main Mac)

Still in the `LendScreen` directory:

```sh
xcodegen generate
xcodebuild -project LendScreen.xcodeproj -scheme Sender -configuration Release -derivedDataPath build build
xcodebuild -project LendScreen.xcodeproj -scheme Receiver -configuration Release -derivedDataPath build build
```

**You should see** `** BUILD SUCCEEDED **` at the end of both builds, and `LendScreenSender.app` and `LendScreenReceiver.app` in `build/Build/Products/Release/`.

### 4. Put one app on each Mac

On the main Mac, drag `LendScreenSender.app` into Applications and leave it there; launch at login and system permissions are tied to that location. AirDrop `LendScreenReceiver.app` to the second Mac and drag it into Applications there. For later updates, quit the old version before replacing it, on both Macs.

**You should see** one app in the Applications folder of each Mac.

### 5. Connect the cable and open Sender (main Mac)

Connect the two Macs and check that Thunderbolt Bridge is connected in System Settings → Network. Open `LendScreenSender.app`. If macOS blocks it, go to System Settings → Privacy & Security and choose Open Anyway. Allow local network access when asked.

**You should see** a two-display icon in the menu bar and a control panel reading 「等待 Air 连接」 (waiting for Air). In the interface, "Air" means the second Mac and "Pro" means the main Mac.

### 6. Open Receiver and grant permissions (second Mac, then main Mac)

On the second Mac, open `LendScreenReceiver.app` and allow local network access there too. Because it arrived by AirDrop, macOS is more likely to block it; if so, choose Open Anyway in System Settings → Privacy & Security on that Mac. It starts as a small window and looks for the main Mac on its own.

The first connection also needs Screen Recording permission on the main Mac. Turn on Lend Screen Sender in System Settings → Privacy & Security → Screen & System Audio Recording, then click 「退出」 (Quit) at the bottom of the control panel and reopen Sender. To use the second Mac's keyboard and trackpad, also turn on Lend Screen Sender in Privacy & Security → Accessibility.

**You should see** the second Mac go full screen, and a display named Lend Screen in System Settings → Displays on the main Mac.

### 7. Drag a window across (main Mac)

In System Settings → Displays, arrange Lend Screen to match your desk, then drag a window toward it.

**You should see** the window on the second Mac, and be able to use it. That's the whole setup. For a third screen, connect your iPad with Sidecar.

<a id="usage"></a>

## Everyday use

| To do this | Do this |
| --- | --- |
| Quit Receiver | Press `⌃⌥⌘Q` (Control + Option + Command + Q) on the second Mac |
| See frame rate and latency | Press `⌃⌥⌘S` on the second Mac |
| Sharpen small colored text | In Sender's control panel, open 「高级与诊断」 (Advanced) and turn on 「更清晰的彩色小字（4:4:4）」 (sharper small colored text). It is off by default and adds latency and bandwidth |
| Stop the second Mac's input from controlling the main Mac | Turn off 「使用 Air 的键盘和触控板」 (use Air's keyboard and trackpad) in Sender's control panel, or 「用本机键盘和触控板操作 Pro」 (control Pro with this Mac's keyboard and trackpad) in Receiver's menu. Both are on by default |
| Open at login | Turn on 「登录时启动」 (launch at login) in Sender's control panel and 「登录时自动打开」 (open automatically at login) in Receiver's menu separately. Both are off by default |

To change a setting in Receiver's menu, unplug the cable first. After about 3 seconds Receiver returns to a small window and its menu is available. Plug back in and it goes full screen again.

### If it doesn't connect

| Symptom | Check first |
| --- | --- |
| Receiver keeps searching | Thunderbolt Bridge is connected, the cable is Thunderbolt or USB4, and both Macs allow local network access. Being on the same Wi-Fi doesn't help |
| Connected, but no picture | Sender has Screen Recording permission on the main Mac, and was reopened after you granted it |
| Picture, but no keyboard or trackpad | The input switches on both sides, and Accessibility permission on the main Mac |
| Text looks soft | Whether Lend Screen is set to 1440×932 in Displays on the main Mac, then display scaling on the second Mac. If only small colored text is soft, try 4:4:4 |

<a id="sidecar"></a>

### When Sidecar shows the wrong screen

After the virtual display or Sidecar reconnects, the iPad and the second Mac may show the same screen. Click 「恢复显示连接…」 (restore display connection) in Sender's control panel, tick the box confirming which screens are connected, choose a method, and click 「开始恢复」 (start recovery). The default is manual: you disconnect iPad Sidecar and reconnect it when prompted. You can instead choose 「自动重连 iPad（实验）」 (reconnect iPad automatically, experimental), and Sender does both. It then rebuilds the virtual display, and you check the marker on each screen before confirming. Reconnecting by hand and letting Sender reconnect during a recovery you start each passed three rounds on my three-screen setup; other cases are not fully tested. See [Sidecar recovery](./docs/sidecar-recovery_EN.md).

## Measured performance

On December 12, 2026, using the version before the rename, I sent the picture from an M4 Max MacBook Pro to an M3 MacBook Air with iPad Sidecar connected. In a 32-second color-change test, the Air received 57.8 frames per second on average, with an average of 8.24 ms from capture to display submission, not counting the screen's own refresh. Another run that day reached only 44–48 frames per second. Sidecar was connected and the picture was correct then too; the run came after restarting Sender and before going through the recovery flow. The two runs had different conditions, so they don't show that reconnecting raises the frame rate.

With an earlier version that sent compressed video, a phone photo of clocks on both screens on October 24, 2026 showed a difference of about 50 ms, with an uncertainty of about ±16 ms. That missed the 33 ms target. Methods and the remaining figures are in [Measurements](./docs/measurements_EN.md).

## How it works

Sender creates a virtual display on the main Mac, captures it, and sends the picture to Receiver over Thunderbolt Bridge. By default it sends raw pixels without compression. If only the cursor moves or a small area changes, it sends just that part. Keyboard and trackpad input comes back over the same connection. [How it works](./docs/how-it-works_EN.md) has the diagram, the details of each path, and links to the development records.

To change the code, start with [Sender](./Sender/Sources/), [Receiver](./Receiver/Sources/), and the [Shared](./Shared/) code used by both.

## License and acknowledgements

This project is open source under the [MIT License](./LICENSE). Use, modification, distribution, and commercial use are permitted with the copyright and permission notices retained.

The private virtual-display API declarations were informed by [DeskPad](https://github.com/Stengo/DeskPad) and trace back to [KhaosT/CGVirtualDisplay](https://github.com/KhaosT/CGVirtualDisplay). Sidecar disconnection and reconnection were informed by [SidecarLauncher](https://github.com/Ocasio-J/SidecarLauncher). Their copyright and license notices are preserved in [third-party notices](./THIRD_PARTY_NOTICES.md).

Lend Screen is an independent open-source project. It is not affiliated with, authorized by, or endorsed by Apple. Mac, MacBook, iPad, AirPlay, and Sidecar are trademarks of Apple Inc.

For problems or suggestions, open an [issue](https://github.com/Shaojie66/LendScreen/issues) with your hardware, macOS version, what you saw, and statistics with personal details removed. If Lend Screen helps you put another Mac's screen to use, a [Star](https://github.com/Shaojie66/LendScreen) is welcome.
