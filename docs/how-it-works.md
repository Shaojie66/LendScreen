[English](./how-it-works_EN.md) · [返回 README](../README.md)

# 工作原理

```mermaid
flowchart LR
    V["Sender: CGVirtualDisplay"] --> C["ScreenCaptureKit"]
    C --> N["NV12"] --> T
    C --> E["VideoToolbox encoder"]
    E --> T["TCP over Thunderbolt Bridge"]
    C --> P["Small cumulative patch"] --> T
    V --> M["Cursor image / position"] --> T
    T --> O["Receiver overlay layers"]
    T --> D["Receiver: VideoToolbox decoder"]
    D --> L["AVSampleBufferDisplayLayer"]
    T --> B["NV12 pixel buffer"] --> L
    R["Receiver keyboard / trackpad"] -. "Input events over TCP" .-> I["Sender: CGEvent"]
    I -.-> V
```

两端协商支持后，Sender 可单独发送光标形状和位置。光标移出虚拟屏时，Receiver 隐藏图层。启动时取不到系统光标则继续随视频抓取。自上次完整画面以来，变化区域的外接矩形不超过 32,768 像素时，Sender 可以只发送这块区域的 RGBA 像素。若 LZ4 无损压缩能缩小数据包，就发送压缩结果。Receiver 按底帧编号叠加。未协商成功、变化信息缺失、范围过大或需要关键帧时发送完整画面。局部更新仍可能比压缩视频更占带宽。[双机实测](./overlay-device-test.md)中，静态背景上的小块动画绕过了整帧编码，大块动画的编码耗时在新旧版本中都出现波动。

两端通过雷雳网桥协商成功后，默认的 2880×1864、4:2:0 完整画面直接传输 NV12 像素。每秒 60 帧约需 3.87 Gbit/s。Receiver 提交显示后确认帧号，Sender 等待期间只保留最新一张待发画面。统计中的“提交显示”不包含屏幕刷新。详见[像素直传实测](./raw-pixel-device-test.md)。

Bonjour 负责发现服务。Sender 只在 `bridge0` 上监听和广播，连接就绪后再核对一次网卡，只要涉及别的网卡或取不到网卡就断开，被断开的连接不影响正在用的接收端。Receiver 也把连接绑定到 `bridge0`，避免同网段路由把流量带到 Wi-Fi，就绪后同样核对网卡，不通过就断开重连。网桥消失、回来或地址变化时，Sender 约 1 秒内重建监听，不用重启。传输没有加密，也不验证对方身份，能插上那根线的机器就能连。副 Mac 插到冒充 Sender 的机器上，Receiver 也会自动连上，并把键鼠操作发过去。核实方法和没测到的部分见 [M3 记录](./M3-cross-machine.md#只接受雷雳网桥2026-12-25)。4:4:4 和未协商直传的连接使用硬件视频编解码，积压时丢帧并请求关键帧，减少排队。输入事件沿同一连接返回 Sender，再由 `CGEvent` 注入。

源码入口：[Sender](../Sender/Sources/)、[Receiver](../Receiver/Sources/)、[共享协议与显示模块](../Shared/)。编码器取舍与本机回环数据见 [M2 报告](./M2-loopback.md)。

## 画质设置

默认 2880×1864 像素、1440×932 点 HiDPI、60 Hz。4:4:4 色度可以改善彩色小字，代价是更高码率和延迟，接收端不支持时回退 4:2:0，实验条件见 [M4 记录](./M4-polish.md)。

## 还没做的

Metal 直接呈现已讨论，但当前暂缓，尚未实现，延迟仍有优化空间。

## 开发记录

[M0 环境](./M0-environment.md) · [M1 虚拟屏与随航](./M1-virtual-display.md) · [M2 本机回环](./M2-loopback.md) · [M3 跨机](./M3-cross-machine.md) · [M4 画质与重连](./M4-polish.md) · [M5 键鼠](./M5-input.md) · [M6 与屏幕共享共存](./M6-coexist.md) · [像素直传](./raw-pixel-device-test.md) · [光标与局部更新](./overlay-device-test.md)。
