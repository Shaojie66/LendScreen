[Back to README](../README_EN.md) · Source reports, in Chinese: [pixel transfer](./raw-pixel-device-test.md), [cross-machine display](./M3-cross-machine.md), [image quality](./M4-polish.md)

# Measured performance

All of these were measured with the version before the rename to Lend Screen.

## Default pixel transfer

On December 12, 2026, an M4 Max MacBook Pro sent 2880×1864 NV12 frames to an M3 MacBook Air over Thunderbolt Bridge with iPad Sidecar and remote input enabled. In a 32-second color-change test after connection recovery, the Air averaged **57.8 fps** and **8.24 ms** from capture callback to display submission, excluding physical screen refresh. A separate run, after restarting Sender and before the recovery flow, measured 44–48 fps; Sidecar was connected and the picture was correct then too. The two runs had different conditions, so they do not show that reconnecting raises the frame rate. See the [three-display results and source checks](./raw-pixel-device-test.md).

## Earlier compressed video implementation

These observations come from development records dated **2026-10-24**: M4 Max MacBook Pro → M3 MacBook Air over Thunderbolt Bridge, 2880×1864 video with default 4:2:0 chroma and a continuously updating clock. They describe that setup.

| Metric | Recorded value | Measurement scope |
| --- | --- | --- |
| Received frame rate | About 58 fps | Receiver overlay; static content does not continuously produce new frames |
| Actual bitrate | 25.9 Mbps | The test scene at that moment; varies with content |
| Decode time | 2.6 ms | Receiver's decoding stage |
| Capture callback → decode completion | 14.6 ms, maximum 16.0 ms | Pipeline estimate using ping/pong clock-offset correction; excludes Receiver's display compositing and refresh |
| Visible clock difference between screens | About 50 ms | One phone photograph, including presentation; estimated uncertainty of ±16 ms |

Sources: [cross-machine results](./M3-cross-machine.md) and [image quality and photographic measurement](./M4-polish.md). **14.6 ms is not full display latency. The photographic result was about 50 ms, short of the ≤33 ms target.**

Local loopback comparisons showed clearer small colored text with 4:4:4, at higher encoding, decoding, and bandwidth costs. The M3 Receiver has also been verified to handle it. It remains off by default; see [M4](./M4-polish.md) for the experiment conditions.
