import Foundation
import Network

/// 守住「两端都只用雷雳网桥」：Sender 不接受、Receiver 不使用涉及别的网卡的连接。
/// 用真的 StreamServer、StreamClient 和真的套接字，把允许的网卡换成 lo0；只连本机地址，用单独的服务名，不广播正式服务。
/// 不创建显示器、不抓屏、不注入输入。
@main
@MainActor
enum ListenerScopeTests {
    static let serviceType = "_lstest\(getpid() % 100_000)._tcp"
    static var checks = 0, failures = 0
    static func expect(_ ok: Bool, _ message: String, line: Int = #line) {
        checks += 1
        if !ok { failures += 1; print("FAIL line \(line): \(message)") }
    }

    static func main() async {
        testRule()
        await testListenerIsScoped()
        // 各用各的服务和端口，大半时间在等计时器，一起跑
        async let dropped: Void = testUntrustedConnectionIsDropped()
        async let displaced: Void = testRejectedDoesNotDisplaceReceiver()
        async let follows: Void = testListenerFollowsLink()
        async let advertises: Void = testAdvertisesOnlyOnLink()
        async let receiver: Void = testReceiverLeavesUntrustedConnection()
        _ = await (dropped, displaced, follows, advertises, receiver)
        guard failures == 0 else { print("监听范围测试失败 \(failures)/\(checks)"); exit(1) }
        print("监听范围测试通过，共 \(checks) 项")
    }

    // MARK: - 判断

    /// 从正式版的构造方法取规则，防止默认值被改松。
    static func testRule() {
        let scope = StreamServer(gate: OperationGate()).scopeInUse
        for (name, what) in [("en0", "Wi-Fi"), ("en4", "有线网"), ("utun8", "VPN"), ("lo0", "回环"), ("bridge100", "虚拟机网桥"),
                             ("bridge1", "其他网桥"), ("bridge01", "相近名字"), ("ap1", "热点"), ("awdl0", "隔空投送"), ("", "空名字")] {
            expect(!scope.accepts([name]), "\(what) \(name) 应被拒绝")
        }
        expect(!scope.accepts([]), "取不到网卡应被拒绝")
        expect(!scope.accepts(["bridge0", "en0"]), "从 en0 进来、发往网桥地址的连接应被拒绝")
        expect(!scope.accepts(["en0", "bridge0"]), "涉及别的网卡的连接应被拒绝")
        expect(scope.accepts(["bridge0"]), "雷雳网桥应被接受")
        expect(scope.serviceType == AirNet.serviceType, "正式版服务名不变")
        let link = scope.link()
        expect(link == nil || link?.interface.name == "bridge0", "正式版只监听 bridge0")
        expect(InterfaceLink.find("bridge99") == nil, "不存在的网卡应返回空")
        expect(InterfaceLink.find("lo0")?.addresses.contains("127.0.0.1") == true, "应能取到网卡地址")
    }

    // MARK: - 第一层：监听口只属于一块网卡

    /// 就绪后的核对全部放行，只靠监听口自己拦。
    static func testListenerIsScoped() async {
        let h = Harness(accepts: { _ in true })
        await h.start()
        guard let port = await h.port() else { return expect(false, "监听没有起来") }
        for host in ["127.0.0.1", "::1", "fe80::1%lo0"] {
            let c = Client(host, port)
            expect(c.connected, "允许的网卡 \(host) 应能连上")
            c.close()
        }
        let others = otherAddresses()
        if others.isEmpty { print("跳过：这台机器现在没有 lo0 以外的地址，没测到从别的网卡连") }
        let reached = Flag<[String]>([])
        DispatchQueue.concurrentPerform(iterations: others.count) { i in
            let c = Client(others[i].1, port)
            if c.connected { reached.update { $0.append(others[i].0) } }
            c.close()
        }
        expect(reached.value.isEmpty, "从别的网卡的地址不应连上，实际连上了 \(reached.value.sorted())")
        print("已从 lo0 以外的 \(others.count) 个地址试连：\(Set(others.map(\.0)).sorted().joined(separator: " "))")
        h.server.stop()
    }

    // MARK: - 第二层：就绪后再核一次

    /// 监听口放在 lo0，核对用正式规则，相当于第一层失效时有连接漏进来。
    static func testUntrustedConnectionIsDropped() async {
        let h = Harness(accepts: AirNet.isThunderboltBridge(only:))
        await h.start()
        guard let port = await h.port() else { return expect(false, "监听没有起来") }
        let c = Client("127.0.0.1", port)
        c.send(hello + key + ping)
        await sleep(0.8)   // 超过 300 毫秒的 hello 时限
        expect(c.isClosed, "不可信的连接应被断开")
        expect(c.received.isEmpty, "不可信的连接不应收到任何数据")
        expect(!h.server.hasPeer, "不可信的连接不应成为接收端")
        expect(h.displayRequests == 0, "不可信的连接不应触发建屏和抓屏")
        expect(h.inputs == 0, "不可信的连接不应送进输入")
        c.close()
        h.server.stop()
    }

    static func testRejectedDoesNotDisplaceReceiver() async {
        let trusted = Flag(true)
        let h = Harness(accepts: { _ in trusted.value })
        await h.start()
        guard let port = await h.port() else { return expect(false, "监听没有起来") }
        await h.allowInputWithoutCapture()
        let a = Client("127.0.0.1", port)
        await sleep(0.3)
        a.send(hello + key + ping)
        await sleep(0.3)
        expect(h.server.hasPeer, "可信接收端应连上")
        expect(h.inputs == 1, "可信接收端的输入应送达")
        expect(a.received.count == ControlMessage.size, "可信接收端应收到 pong")

        trusted.value = false
        let gone = h.peerGone
        let b = Client("127.0.0.1", port)
        b.send(hello + key + key + ping)
        await sleep(0.8)
        expect(b.isClosed && b.received.isEmpty, "被拒的连接应断开且收不到数据")
        expect(h.inputs == 1, "被拒的连接不应送进输入")
        expect(h.peerGone == gone, "被拒的连接不应让正在用的接收端松开输入")
        a.send(key + ping)
        await sleep(0.3)
        expect(!a.isClosed && h.server.hasPeer, "正在用的接收端应保持连接")
        expect(h.inputs == 2, "正在用的接收端应仍能输入")
        expect(a.received.count == ControlMessage.size, "正在用的接收端应仍能收到 pong")

        // 新的可信接收端仍会顶替旧的
        trusted.value = true
        let c = Client("127.0.0.1", port)
        await sleep(0.3)
        c.send(ping)
        await sleep(0.3)
        expect(a.isClosed, "新接收端应顶替旧的")
        expect(h.server.hasPeer && c.received.count == ControlMessage.size, "新接收端应可用")
        [a, b, c].forEach { $0.close() }
        h.server.stop()
    }

    // MARK: - Receiver 就绪后也核对

    /// 冒充 Sender 的监听口放在 lo0，Receiver 用正式规则时应断开，一个字节都不发。
    static func testReceiverLeavesUntrustedConnection() async {
        let lo0 = InterfaceLink.find("lo0")!.interface
        for trusted in [false, true] {
            let got = Flag(Data()), arrived = Flag(false), wasConnected = Flag(false)
            guard let sender = try? NWListener(using: AirNet.tcpParameters(requiredInterface: lo0)) else {
                return expect(false, "测试监听没有起来")
            }
            sender.newConnectionHandler = { c in
                arrived.value = true
                c.start(queue: .global())
                c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                    if let data { got.update { $0.append(data) } }
                }
            }
            sender.start(queue: .global())
            for _ in 0..<40 where (sender.port?.rawValue ?? 0) == 0 { await sleep(0.1) }
            guard let port = sender.port, port.rawValue != 0 else { return expect(false, "测试监听没有端口") }

            let client = StreamClient()
            client.onState = { if case .connected = $0 { wasConnected.value = true } }
            client.connectForTest(to: .hostPort(host: "127.0.0.1", port: port), via: lo0,
                                  accepts: trusted ? { $0 == ["lo0"] } : nil)
            for _ in 0..<40 where !arrived.value { await sleep(0.1) }
            for _ in 0..<40 where trusted && got.value.isEmpty { await sleep(0.1) }
            client.sendInput(InputEvent(kind: .keyDown))
            await sleep(0.5)
            expect(arrived.value, "Receiver 应发起过连接")
            if trusted {
                expect(wasConnected.value && !got.value.isEmpty, "可信网卡上应进入已连接并发出能力")
            } else {
                expect(!wasConnected.value, "不可信网卡上不应进入已连接，否则会全屏并转发键鼠")
                expect(got.value.isEmpty, "不可信网卡上不应发出任何数据")
            }
            sender.cancel()
        }
    }

    // MARK: - 网桥消失、出现、换序号

    static func testListenerFollowsLink() async {
        let lo0 = InterfaceLink.find("lo0")!
        let link = Flag<InterfaceLink?>(nil)
        let h = Harness(accepts: { _ in true }, link: { link.value })
        await h.start()
        await sleep(0.3)
        expect(h.server.listeningPort == nil, "网桥不在时不应监听")
        expect(h.server.state == .listening, "网桥不在时应显示等待连接")
        await h.allowInputWithoutCapture()

        link.value = lo0
        guard let first = await h.port() else { return expect(false, "网桥出现后应自动开始监听") }
        let a = Client("127.0.0.1", first)
        await sleep(0.3)
        expect(h.server.hasPeer, "网桥出现后应能连上")

        // 序号或地址变了要换监听口，不能碰已经连上的接收端
        link.value = InterfaceLink(interface: lo0.interface, addresses: lo0.addresses + ["changed"])
        await sleep(1.6)
        let second = h.server.listeningPort
        expect(second != nil && second != first, "网桥变化后应重建监听")
        a.send(ping)
        await sleep(0.3)
        expect(!a.isClosed && a.received.count == ControlMessage.size, "重建监听不应断开正在用的接收端")

        link.value = nil
        await sleep(1.6)
        expect(h.server.listeningPort == nil, "网桥消失后应停止监听")
        if let second {
            let late = Client("127.0.0.1", second)
            expect(!late.connected, "网桥消失后不应再能连上")
            late.close()
        }
        // 断开后必须报告等待连接，否则虚拟屏不会收起
        let states = h.listeningReports
        a.close()
        await sleep(0.5)
        expect(!h.server.hasPeer && h.listeningReports > states, "网桥不在时接收端断开也应通知界面")

        link.value = lo0
        guard let third = await h.port() else { return expect(false, "网桥回来后应自动恢复监听") }
        let again = Client("127.0.0.1", third)
        await sleep(0.3)
        expect(h.server.hasPeer, "网桥回来后应能重新连上")
        again.close()
        h.server.stop()
    }

    // MARK: - Bonjour

    static func testAdvertisesOnlyOnLink() async {
        let h = Harness(accepts: { _ in true })
        let seen = Flag<Set<String>>([])
        let browser = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: NWParameters())
        browser.browseResultsChangedHandler = { results, _ in
            let names = results.flatMap { $0.interfaces.map(\.name) }
            seen.update { $0.formUnion(names) }
        }
        browser.start(queue: .global())
        await h.start()
        for _ in 0..<80 where seen.value.isEmpty { await sleep(0.1) }
        await sleep(1)   // 等其他网卡上的结果，如果有的话
        if seen.value.isEmpty {
            print("跳过：没有浏览到 Bonjour 服务（可能是没有本地网络权限），没测到广播范围")
        }
        expect(seen.value.isSubset(of: ["lo0"]), "只应在允许的网卡上广播，实际 \(seen.value.sorted())")
        browser.cancel()
        h.server.stop()
    }

    // MARK: - 工具

    static let hello = ControlMessage(kind: .hello, a: 0).encoded()
    static let ping = ControlMessage(kind: .ping, a: 1).encoded()
    static let key = InputEvent(kind: .keyDown).encoded()

    static func sleep(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// lo0 以外每块网卡上的地址，每块最多取 IPv4、IPv6 各一个。
    static func otherAddresses() -> [(String, String)] {
        guard let names = if_nameindex() else { return [] }
        defer { if_freenameindex(names) }
        var result: [(String, String)] = []
        var i = 0
        while let raw = names[i].if_name {
            let name = String(cString: raw)
            i += 1
            guard name != "lo0", let all = InterfaceLink.find(name)?.addresses else { continue }
            if let v4 = all.first(where: { $0.contains(".") }) { result.append((name, v4)) }
            if let v6 = all.first(where: { $0.contains(":") }) { result.append((name, v6)) }
        }
        return result
    }

    final class Flag<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: T
        init(_ value: T) { stored = value }
        var value: T {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
        func update(_ change: (inout T) -> Void) { lock.withLock { change(&stored) } }
    }

    @MainActor
    final class Harness {
        let gate = OperationGate()
        let server: StreamServer
        private let inputCount = Flag(0), goneCount = Flag(0)
        private(set) var displayRequests = 0, listeningReports = 0
        var inputs: Int { inputCount.value }
        var peerGone: Int { goneCount.value }

        init(accepts: @escaping ([String]) -> Bool, link: @escaping () -> InterfaceLink? = { InterfaceLink.find("lo0") }) {
            server = StreamServer(gate: gate, testScope: .init(link: link, accepts: accepts, serviceType: serviceType))
            server.displayProvider = { [weak self] in self?.displayRequests += 1; return nil }
            server.onInput = { [inputCount] _ in inputCount.update { $0 += 1 } }
            server.onInputPeerGone = { [goneCount] in goneCount.update { $0 += 1 } }
            server.onStateChange = { [weak self] in if $0 == .listening { self?.listeningReports += 1 } }
        }

        func start() async { server.start() }

        func port() async -> UInt16? {
            for _ in 0..<40 {
                if let p = server.listeningPort, p != 0 { return p }
                await sleep(0.1)
            }
            return nil
        }

        /// 暂停推流（没有虚拟屏可抓），再打开输入，只看连接和输入的去向。
        func allowInputWithoutCapture() async {
            try? await server.pauseAndWait()
            gate.streamReady(gate.ticket!)
        }
    }

    /// 普通 BSD 套接字客户端，不受 Network.framework 的网卡选择影响。
    final class Client {
        private let fd: Int32
        let connected: Bool
        private var ended = false
        private var pending = Data()

        init(_ host: String, _ port: UInt16) {
            var hints = addrinfo(), list: UnsafeMutablePointer<addrinfo>?
            hints.ai_flags = AI_NUMERICHOST
            hints.ai_socktype = SOCK_STREAM
            guard getaddrinfo(host, String(port), &hints, &list) == 0, let info = list?.pointee else {
                fatalError("地址无法解析：\(host)")
            }
            defer { freeaddrinfo(list) }
            fd = socket(info.ai_family, SOCK_STREAM, 0)
            var on: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            _ = connect(fd, info.ai_addr, info.ai_addrlen)
            var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            var error: Int32 = ETIMEDOUT, size = socklen_t(4)
            if poll(&p, 1, 500) == 1 { getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size) }
            connected = error == 0
        }

        func send(_ data: Data) { _ = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) } }

        /// 上次读取之后到的数据。
        var received: Data { drain(); defer { pending = Data() }; return pending }
        var isClosed: Bool { drain(); return ended }

        private func drain() {
            var buffer = [UInt8](repeating: 0, count: 4096)
            while !ended {
                let n = read(fd, &buffer, buffer.count)
                if n > 0 { pending.append(contentsOf: buffer[0..<n]); continue }
                if n == 0 || errno != EAGAIN { ended = true }
                return
            }
        }
        func close() { Darwin.close(fd) }
    }
}

/// 测试不写用户的日志文件。
enum Log { static func info(_ message: String) {} }
