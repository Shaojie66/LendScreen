import AppKit

/// 只实例化本进程内未显示的面板；所有控制器操作均为计数替身。
@main
@MainActor
enum ControlPanelTests {
    static var checks = 0
    static func expect(_ value: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        precondition(value(), message)
    }

    static func find(_ id: String, in view: NSView) -> NSView? {
        if view.identifier?.rawValue == id { return view }
        for child in view.subviews { if let match = find(id, in: child) { return match } }
        return nil
    }

    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        NSApp.appearance = NSAppearance(named: .aqua)
        let control = ControlPanel()
        var automaticRecovery = true
        control.toggles = [
            .init(title: "自动恢复随航连接", detail: "iPad 重连后自动重置显示连接，最后仍需核对画面。", get: { automaticRecovery }, set: { automaticRecovery = $0 }),
            .init(title: "断开 Air 时收回桌面", detail: "约 3 秒后关闭扩展屏，将窗口移回主屏。", get: { true }, set: { _ in }),
            .init(title: "更清晰的彩色小字（4:4:4）", detail: "可能增加延迟和带宽，默认关闭。", section: .advanced, get: { false }, set: { _ in }),
            .init(title: "使用 Air 的键盘和触控板", detail: "将输入发送到扩展桌面，首次使用需要辅助功能权限。", get: { true }, set: { _ in }),
            .init(title: "登录时启动", get: { false }, set: { _ in })
        ]
        var starts = 0, cancels = 0, confirms = [RecoveryConfirmation]()
        var announcements = [String]()
        control.announce = { announcements.append($0) }
        var rejectedClick: RecoveryConfirmation?
        var rejectDuringClick: (() -> Void)?
        control.recoveryActions = .init(begin: { starts += 1 }, cancel: { cancels += 1 }, resumeOnly: {},
                                       confirm: {
                                           if let rejectDuringClick { rejectedClick = $0; rejectDuringClick(); return false }
                                           confirms.append($0)
                                           return true
                                       }, failed: {}, showMarkers: {})
        let connected = ControlPanel.Status(connection: .streaming, specification: "雷雳网桥 · 1440 × 932 点 @2x · 60 Hz",
                                            input: .enabled, automaticRecovery: "监测中，iPad 重连后将自动恢复",
                                            diagnostic: "HEVC · 三块显示器在线")
        control.update(status: connected, displayRunning: true, loopbackRunning: false, stats: "抓屏 58 fps · 编码 11.0 ms · 150 Mbps")
        let panel = NSApp.windows.first { $0.title == "Lend Screen" }!
        panel.setContentSize(NSSize(width: 520, height: 520))
        let root = panel.contentView!
        let advanced = find("advanced.content", in: root)!
        let disclose = find("advanced.toggle", in: root) as! NSButton
        let chroma = find("setting.2", in: root) as! NSButton
        let title = find("status.title", in: root) as! NSTextField
        let input = find("status.input", in: root) as! NSTextField
        func checkHeader(_ heading: String, _ message: String) {
            expect(title.stringValue == heading && input.stringValue == message, "unexpected header: \(title.stringValue), \(input.stringValue)")
            expect(title.accessibilityValue() == heading && input.accessibilityValue() == message,
                   "VoiceOver should read the current header and input status")
        }
        expect(advanced.isHidden && chroma.isHiddenOrHasHiddenAncestor, "advanced diagnostics start collapsed")
        expect(disclose.accessibilityLabel() == "高级与诊断", "collapsed disclosure announces its action instead of the symbol direction")
        expect(title.stringValue == "Air 已连接", "explicit connection status provides concise header")
        try render(root, name: "normal-light")
        disclose.performClick(nil)
        expect(!advanced.isHidden && !chroma.isHiddenOrHasHiddenAncestor, "all advanced settings remain reachable")
        expect(disclose.accessibilityLabel() == "收起高级与诊断", "expanded disclosure announces its current action")
        control.update(status: connected, displayRunning: true, loopbackRunning: false, stats: "新的统计数据")
        expect(!advanced.isHidden, "frequent status refresh preserves disclosure choice")
        try render(root, name: "advanced-light")
        disclose.performClick(nil)
        expect(advanced.isHidden, "diagnostics can collapse again")
        let dark = NSAppearance(named: .darkAqua)!
        panel.appearance = dark
        NSApp.appearance = dark
        try render(root, name: "normal-dark")
        panel.appearance = NSAppearance(named: .aqua)
        NSApp.appearance = NSAppearance(named: .aqua)

        control.update(status: .init(connection: .waiting, specification: nil, input: .permissionRequired),
                       displayRunning: false, loopbackRunning: false, stats: nil)
        expect(title.stringValue == "等待 Air 连接" && input.stringValue.contains("权限"), "waiting and missing permission remain distinct")
        control.update(status: .init(connection: .stopping, specification: nil, input: .paused),
                       displayRunning: false, loopbackRunning: false, stats: nil)
        checkHeader("正在关闭扩展屏", "输入已暂停")
        control.update(status: .init(connection: .stopped, specification: nil, input: .disabled),
                       displayRunning: false, loopbackRunning: false, stats: nil)
        expect(title.stringValue == "连接服务未启动" && input.stringValue.contains("关闭"), "stopped service and disabled input are explicit")
        control.update(status: connected, displayRunning: true, loopbackRunning: false, stats: nil)
        control.revealRecovery()
        let automatic = find("setting.0", in: root) as! NSButton
        automatic.performClick(nil)
        expect(!automaticRecovery && automatic.state == .off, "automatic recovery setting invokes its controller action")
        automaticRecovery = true
        control.refreshToggleValues()
        expect(automatic.state == .on, "controller rejection or external setting change is reflected in checkbox")
        let begin = find("recovery.begin", in: root) as! NSButton
        let environment = find("recovery.environment", in: root) as! NSButton
        let confirm = find("recovery.confirm", in: root) as! NSButton
        let method = find("recovery.method", in: root) as! NSPopUpButton
        expect(control.recoveryMethod == .manual, "proven manual recovery remains initial default")
        var policy = RecoveryPolicy()
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: nil), operation: 0)
        expect(!begin.isEnabled, "must explicitly confirm environment")
        begin.performClick(nil)
        expect(starts == 0, "disabled begin cannot start a recovery")
        environment.performClick(nil)
        expect(begin.isEnabled && control.confirmedSidecar, "environment enables begin")
        expect(begin.keyEquivalent == "\r" && begin.acceptsFirstMouse(for: nil), "start retains keyboard default action and first click")
        begin.performClick(nil)
        expect(starts == 1, "one click invokes one controller operation")
        for choice in RecoveryMethod.allCases {
            method.selectItem(at: choice.rawValue)
            expect(control.recoveryMethod == choice, "picker selects exact recovery method")
        }
        method.selectItem(at: RecoveryMethod.manual.rawValue)
        try render(root, name: "intro")

        let builtin = TopologyDisplay(id: 1, builtin: true, main: true)
        let owned = TopologyDisplay(id: 8, builtin: false)
        let sidecar = TopologyDisplay(id: 12, builtin: false, x: 100)
        expect(policy.begin(TopologySnapshot([builtin, owned, sidecar]), ownedID: 8, now: 0), "fixture baseline")
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: nil), operation: 1)
        expect(begin.isHidden, "no duplicate start during stop")
        expect(!(find("display.toggle", in: root) as! NSButton).isEnabled, "recovery presentation disables ordinary display controls")
        checkHeader("正在恢复显示连接", "输入已暂停")
        try render(root, name: "stopping-light")
        expect(method.isHidden && !method.isEnabled, "method cannot change during an active recovery")
        expect(confirm.superview!.isHidden, "no confirmation during stop")
        policy.stopped(now: 0)
        observe(&policy, TopologySnapshot([builtin]), from: 1)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: nil), operation: 1)
        try render(root, name: "reconnect")
        observe(&policy, TopologySnapshot([builtin, sidecar]), from: 3)
        policy.created(20, now: 5)
        var recreated = owned; recreated.id = 20
        let complete = TopologySnapshot([builtin, sidecar, recreated])
        observe(&policy, complete, from: 5)
        policy.observeDelivery(42, now: 7)
        observe(&policy, complete, from: 7)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 42), operation: 1)
        let detail = find("recovery.detail", in: root) as! NSTextField
        expect(!detail.stringValue.contains("重新核对"), "initial delivery is not a reconnect")
        checkHeader("画面待确认", "输入已暂停 · 画面确认后恢复")
        expect(confirm.isEnabled && !confirm.isHiddenOrHasHiddenAncestor && confirms.isEmpty, "ready for direct confirmation without automatic approval")
        for i in 0..<3 {
            expect(find("recovery.screen.\(i)", in: root) == nil, "no per-screen checkboxes")
        }
        expect(confirm.keyEquivalent.isEmpty && begin.keyEquivalent.isEmpty, "Return cannot accidentally unlock input")
        confirm.performClick(nil)
        expect(confirms.count == 1 && confirms.first?.frameID == 42 && confirms.first?.operation == 1,
               "one click submits exactly the displayed stream and operation")
        try render(root, name: "confirm")
        panel.appearance = dark; NSApp.appearance = dark
        try render(root, name: "confirm-dark")
        panel.appearance = NSAppearance(named: .aqua); NSApp.appearance = NSAppearance(named: .aqua)
        let replacement = RecoveryPresentation(policy: policy, frameID: 43)
        rejectDuringClick = { [weak control] in control?.updateRecovery(replacement, operation: 1) }
        confirm.performClick(nil)
        expect(rejectedClick?.frameID == 42 && detail.stringValue.contains("等待连接稳定"),
               "switch during click rejects the displayed stream and explains the wait")
        expect(detail.stringValue.contains("重新核对"), "direct stream replacement prompts without a disconnected poll")
        expect(!confirm.isEnabled && announcements.count == 2 && announcements[0].contains("重新核对") && announcements[1].contains("等待连接稳定"),
               "only the replacement announces and it cannot borrow the first stream's stability")
        policy.observeDelivery(43, now: 8.75)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 43), operation: 1)
        expect(!confirm.isEnabled && detail.stringValue.contains("重新核对"), "wait for stable replacement")
        observe(&policy, complete, from: 9)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 43), operation: 1)
        var staleStreams: [UInt64] = []
        func checkStableStream(_ id: UInt64) {
            expect(confirm.isEnabled && detail.stringValue.contains("Air 已重新连接"), "stable stream still asks for a recheck")
            if detail.stringValue.contains("确认未生效") { staleStreams.append(id) }
        }
        checkStableStream(43)
        rejectDuringClick = {}
        confirm.performClick(nil)
        expect(detail.stringValue.contains("确认未生效"), "rejected button click immediately explains failure")
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 43), operation: 1, notice: "请核对三屏排列")
        expect(detail.stringValue.contains("确认未生效") && detail.stringValue.contains("请核对三屏排列")
               && detail.stringValue.contains("Air 已重新连接"), "rejection survives polling alongside other warnings")
        expect(announcements.count == 3 && announcements.last!.contains("确认未生效"), "polls do not repeat either alert")
        panel.setContentSize(NSSize(width: 480, height: 700))
        try render(root, name: "replacement")
        expect(detail.bounds.height >= detail.fittingSize.height && detail.convert(detail.bounds, to: root).minY >
               confirm.convert(confirm.bounds, to: root).maxY, "combined warnings fit above confirmation at minimum width")
        expect(confirm.isEnabled && confirms.count == 1 && confirms.first?.frameID == 42, "replacement cannot reuse click")
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: nil), operation: 1)
        confirm.performClick(nil)
        checkHeader("正在恢复显示连接", "输入已暂停")
        expect(!confirm.isEnabled && confirms.count == 1, "disconnected stream blocks confirmation")
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 43), operation: 1)
        (find("recovery.cancel", in: root) as! NSButton).performClick(nil)
        expect(cancels == 1 && confirms.count == 1, "cancel reaches only the cancellation handler")

        var cancelled = policy
        cancelled.pause("用户取消；推流和输入仍暂停", now: 10.75)
        control.updateRecovery(RecoveryPresentation(policy: cancelled, frameID: nil), operation: 2)
        control.update(status: connected, displayRunning: true, loopbackRunning: false, stats: nil)
        checkHeader("恢复已暂停", "输入已暂停 · 请选择如何继续")
        expect(confirm.isHiddenOrHasHiddenAncestor && !confirm.isEnabled && !begin.isHidden && detail.stringValue.contains("用户取消"),
               "cancel keeps retry choices without offering confirmation")
        try render(root, name: "cancelled")
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 43), operation: 1)

        policy.pause("显示器配置改变，请确认没有连接其他显示器后重新开始", now: 10.75)
        let paused = RecoveryPresentation(policy: policy, frameID: nil)
        rejectDuringClick = { [weak control] in control?.updateRecovery(paused, operation: 2) }
        confirm.performClick(nil)
        expect(detail.stringValue.contains("确认未生效") && detail.stringValue.contains("显示器配置改变")
               && !detail.stringValue.contains("Air 已重新连接") && !detail.stringValue.contains("再确认")
               && announcements.last!.contains("已暂停"), "late rejection preserves pause reason without unavailable action")
        checkHeader("恢复已暂停", "输入已暂停 · 请选择如何继续")
        expect(!begin.isHidden && begin.isEnabled, "paused recovery offers a retry")
        expect(confirm.superview!.isHidden, "paused recovery cannot claim completion")
        try render(root, name: "paused")
        panel.setContentSize(NSSize(width: 480, height: 700))
        let longNotice = String(repeating: "连接尚未稳定，请检查 iPad 和 Air 的连接状态。", count: 12)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: nil), operation: 2, notice: longNotice)
        try render(root, name: "narrow-error")
        expect((find("recovery.detail", in: root) as! NSTextField).stringValue.contains(longNotice), "long error remains complete at minimum width")
        policy.resumeManually(now: 11)
        policy.observeDelivery(44, now: 12)
        observe(&policy, complete, from: 12)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 44), operation: 3)
        expect(!detail.stringValue.contains("确认未生效") && !detail.stringValue.contains("重新核对"),
               "new operation clears both warnings")
        var waiting = policy
        waiting.observeDelivery(nil, now: 15)
        let lost = RecoveryPresentation(policy: waiting, frameID: nil)
        rejectDuringClick = { [weak control] in control?.updateRecovery(lost, operation: 3) }
        confirm.performClick(nil)
        rejectDuringClick = nil
        expect(detail.stringValue.contains("确认未生效") && !confirm.isEnabled, "lost delivery shows rejection")
        expect(announcements.last!.contains("等待 Air") && !detail.stringValue.contains("再确认"), "lost stream asks to wait")
        let beforeReconnect = announcements.count
        policy = waiting
        policy.observeDelivery(45, now: 16)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 45), operation: 3)
        observe(&policy, complete, from: 16)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 45), operation: 3)
        expect(announcements.count == beforeReconnect + 1 && announcements.last!.contains("重新核对"),
               "one reconnect announcement across waiting and stable polls")
        expect(detail.stringValue.contains("Air 已重新连接") && detail.stringValue.contains("重新核对"),
               "reconnect after waiting also prompts for Mac and Air")
        checkStableStream(45)
        try render(root, name: "stable-reconnect")
        expect(confirm.isEnabled, "Mac and Air can be confirmed directly")
        confirm.performClick(nil)
        expect(confirms.count == 2 && confirms.last?.manualResume == true && confirms.last?.frameID == 45,
               "Lend Screen-only confirmation carries its own scope")
        for id: UInt64 in 46...48 {
            let now = 18 + Double(id - 46) * 2
            policy.observeDelivery(id, now: now)
            control.updateRecovery(RecoveryPresentation(policy: policy, frameID: id), operation: 3)
            observe(&policy, complete, from: now)
            let stable = RecoveryPresentation(policy: policy, frameID: id)
            control.updateRecovery(stable, operation: 3)
            control.updateRecovery(stable, operation: 3)
            checkStableStream(id)
        }
        expect(announcements.count == beforeReconnect + 4 && announcements.suffix(4).allSatisfy { $0.contains("Air 已重新连接") },
               "each new stream announces only one recheck")
        try render(root, name: "stable-switch")
        // 连续切换时中间流未稳定，最后一条流首次出现在面板上时已稳定。
        rejectDuringClick = {}
        confirm.performClick(nil)
        let beforeRapidSwitch = announcements.count
        policy.observeDelivery(49, now: 24)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 49), operation: 3)
        checkHeader("正在恢复显示连接", "输入已暂停")
        expect(!confirm.isEnabled && detail.stringValue.contains("等待连接稳定"), "keep rejection while switching")
        policy.observeDelivery(50, now: 24.25)
        observe(&policy, complete, from: 24.25)
        control.updateRecovery(RecoveryPresentation(policy: policy, frameID: 50), operation: 3, notice: "请核对排列")
        checkStableStream(50)
        expect(detail.stringValue.contains("请核对排列") && announcements.count == beforeRapidSwitch + 2
               && announcements.suffix(2).allSatisfy { $0.contains("Air 已重新连接") },
               "rapid replacement keeps notice and announces only stream changes")
        expect(staleStreams.isEmpty, "old rejection remains on stable streams \(staleStreams)")
        expect(!panel.isVisible, "layout checks never present the window")
        print("PASS: \(checks) offscreen control-panel checks; no Sender or display connection started")
    }

    static func observe(_ policy: inout RecoveryPolicy, _ snapshot: TopologySnapshot, from: Double) {
        for i in 0...6 { _ = policy.observe(snapshot, now: from + Double(i) * 0.25, reconfiguredAt: from) }
    }

    static func render(_ root: NSView, name: String) throws {
        root.layoutSubtreeIfNeeded()
        if let scroll = root.subviews.first(where: { $0 is NSScrollView }) as? NSScrollView,
           let document = scroll.documentView {
            root.window?.setContentSize(NSSize(width: root.bounds.width, height: min(1000, max(300, document.fittingSize.height))))
            root.layoutSubtreeIfNeeded()
        }
        expect(!root.hasAmbiguousLayout, "root layout has explicit constraints")
        // PDF 绘制遍历离屏视图；cacheDisplay 对未显示的合成层可能只给出透明位图。
        var pdf = Data()
        let appearance = root.effectiveAppearance
        appearance.performAsCurrentDrawingAppearance { pdf = root.dataWithPDF(inside: root.bounds) }
        try pdf.write(to: URL(fileURLWithPath: "build/recovery-guide-\(name).pdf"))
        let document = CGPDFDocument(CGDataProvider(data: pdf as CFData)!)!
        let page = document.page(at: 1)!
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(root.bounds.width),
                                      pixelsHigh: Int(root.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        appearance.performAsCurrentDrawingAppearance {
            context.cgContext.setFillColor(NSColor.windowBackgroundColor.cgColor)
            context.cgContext.fill(root.bounds)
            context.cgContext.drawPDFPage(page)
        }
        // 现代 NSButton 的合成层不会出现在离屏 PDF；直接绘制原生 cell，位置来自实际约束结果。
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        appearance.performAsCurrentDrawingAppearance { drawButtons(in: root, root: root, log: name == "confirm") }
        NSGraphicsContext.restoreGraphicsState()
        let png = bitmap.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: "build/recovery-guide-\(name).png"))
    }

    static func drawButtons(in view: NSView, root: NSView, log: Bool) {
        guard !view.isHidden else { return }
        if let button = view as? NSButton {
            let rect = root.convert(button.bounds, from: button)
            if log { print("CONTROL \(button.identifier?.rawValue ?? button.title) \(rect)") }
            expect(rect.width > 0 && rect.height > 0, "visible controls have usable dimensions")
            // draw 会改变 cell.controlView，使用副本，避免预览破坏后续交互检查。
            (button.cell?.copy() as? NSCell)?.draw(withFrame: rect, in: root)
        }
        for child in view.subviews { drawButtons(in: child, root: root, log: log) }
    }
}
