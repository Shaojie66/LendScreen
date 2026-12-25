[Back to README](../README_EN.md)

# When Sidecar shows the wrong display

Recorded with the version before the rename to Lend Screen.

After virtual-display or Sidecar reconnection, macOS may report independent desktops while streaming content from another screen. The system issue is not eliminated.

Manual and software-controlled Sidecar reconnection each passed three fault-recovery rounds in the same Sender process on the current three-display setup (2026-10-25 to 2026-10-26). An opt-in setting, 「自动恢复随航连接」 (automatically recover the Sidecar connection), off by default, can start the full recovery when the bound target comes back online; this event-triggered path passed its first device round on 2026-10-26 without retriggering itself.

Remote input stays disabled until you visually check the moving markers on each screen and click 「画面正确，恢复输入」 (the picture is correct, resume input) once. For Lend Screen-only restoration, check just the Mac and Air. The panel asks you to check again when the Air reconnects or the stream changes. It also tells you when a stale confirmation is rejected. The single-click flow still needs device testing.

The Lend Screen-only rebuild experiment failed in a mismatch case. Other reconnection, cancellation and sleep/wake cases still need device testing. See the [recovery experiment plan, in Chinese](./sidecar-stream-mismatch-plan.md).
