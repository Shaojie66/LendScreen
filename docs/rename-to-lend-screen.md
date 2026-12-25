# 从 AirDisplay 换到 Lend Screen

软件由 AirDisplay 改名为 Lend Screen，代码、仓库和路径写 LendScreen。`docs/` 里改名前的实测记录也统一换成了新名字，测的仍是当时的旧名版本。

**新旧版本互相找不到，两台 Mac 必须一起换。** 换之前旧版可以照常使用。改名后的两端还没有在真机上连过，下面是按代码和系统机制写的步骤，没有实际走过一遍。

## 哪些东西变了

| 项目 | 旧 | 新 | 影响 |
| --- | --- | --- | --- |
| 本地网络服务 | `_airdisplay._tcp` | `_lendscreen._tcp` | 只换一台会一直停在搜索，不会连错 |
| 应用标识 | `io.github.shaojie66.airdisplay.sender` / `.receiver` | `io.github.shaojie66.lendscreen.sender` / `.receiver` | 系统当成新应用，权限要重新给，设置回到默认值 |
| 应用文件 | `AirDisplaySender.app` / `AirDisplayReceiver.app` | `LendScreenSender.app` / `LendScreenReceiver.app` | 不会覆盖旧版，两份会并存 |
| 虚拟屏名称 | AirDisplay | Lend Screen | 厂商号、产品号、序列号没变；显示器排列能否沿用没有验证 |
| 日志目录 | `~/Library/Logs/AirDisplay` | `~/Library/Logs/LendScreen` | 旧日志留在原处 |

线上传输的帧格式没有改。本软件没有配对记录，也不存密码，这方面没有东西要迁移。

## 更换步骤

1. 编译出新的 Sender 和 Receiver，并把 Receiver 拷到副 Mac。先不打开。
2. 在两台 Mac 的旧版里关掉登录项（Sender 是「登录时启动」，Receiver 是「登录时自动打开」），再退出旧版。两个版本的 Sender 不要同时开着。
3. 新 Sender 放进主力 Mac 的 `/Applications/LendScreenSender.app`，新 Receiver 放进副 Mac 的「应用程序」，分别打开。
4. 重新授权。主力 Mac 上给 Lend Screen Sender 屏幕录制权限，要用副 Mac 的键鼠再给辅助功能；两台都允许本地网络。给完屏幕录制后重新打开 Sender。
5. 重新设置。改过的选项都会回到默认：「更清晰的彩色小字（4:4:4）」关、「使用 Air 的键盘和触控板」开、「断开 Air 时收回桌面」开、「自动恢复随航连接」关、登录项关。
6. 连上后核对画面、键鼠和 iPad 随航。确认正常之前留着旧版，出问题时退出两端新版、重新打开两端旧版就能退回去。
