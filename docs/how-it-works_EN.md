[中文](./how-it-works.md) · [Back to README](../README_EN.md)

# How it works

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

After negotiation, Sender can transmit cursor images and positions separately. Receiver hides the cursor when it leaves the virtual display. If the system cursor is unavailable at startup, capture includes it in the video. When the bounding rectangle of all changes since the last full picture covers at most 32,768 pixels, Sender can send just those RGBA pixels. Receiver matches the patch to its base frame number. Full frames handle missing capabilities or damage metadata, larger changes, and keyframe requests. Sender applies lossless LZ4 compression when it reduces the patch size. Patches can still use more bandwidth than compressed video. In the [two-machine test](./overlay-device-test.md), small animated regions on a static background bypassed full-frame encoding. Encoding time for larger changes varied on both the old and new Sender builds.

After negotiation on the Thunderbolt Bridge, both apps use direct NV12 transfer for full 2880×1864 frames in the default 4:2:0 mode. At 60 fps this requires about 3.87 Gbit/s. Receiver acknowledges each frame after submitting it for display. While waiting, Sender keeps only the latest pending frame. Submission timing excludes screen refresh. See the [pixel transfer tests](./raw-pixel-device-test.md).

Bonjour discovers the service. Receiver binds its connection to `bridge0` so overlapping network routes do not send traffic through Wi-Fi. For 4:4:4 or connections without negotiated raw transfer, the apps use hardware video encoding and decoding. When video backs up, Sender drops frames and requests a keyframe to limit queueing. Input events travel back on the same connection and are injected by Sender using `CGEvent`.

Source entry points: [Sender](../Sender/Sources/), [Receiver](../Receiver/Sources/), and [shared protocol and display code](../Shared/). See [M2](./M2-loopback.md) for encoder tradeoffs and local loopback results.

## Picture settings

The default is 2880×1864 pixels at 1440×932 HiDPI points, 60 Hz. Optional 4:4:4 chroma improves small colored text at the cost of bandwidth and latency, with a 4:2:0 fallback if Receiver lacks support. See [M4](./M4-polish.md) for the experiment conditions.

## Not done yet

Presentation latency can still improve: direct Metal presentation was discussed and deferred; it is not implemented.

## Development records

In Chinese: Development records cover virtual display creation, Sidecar coexistence, cross-machine video, reconnection, and basic input forwarding. This is still an experimental implementation verified on the current hardware combination · [pixel transfer](./raw-pixel-device-test.md) · [cursor and partial updates](./overlay-device-test.md).
