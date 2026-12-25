import Foundation
import Network

/// 网络约定：Bonjour 服务类型、TCP 参数、控制消息、接收端拆包。
enum AirNet {
    static let serviceType = "_lendscreen._tcp"
    /// 雷雳网桥接口名。画面和键鼠只走这块网卡。
    static let bridgeInterfaceName = "bridge0"

    /// 两端共用的唯一判断：这块网卡是不是雷雳网桥。
    /// 只认全名：虚拟机和互联网共享建的网桥叫 bridge100、bridge101……，按前缀或网卡类型都会认错。
    static func isThunderboltBridge(_ name: String) -> Bool { name == bridgeInterfaceName }

    /// 连接涉及的网卡是否只有雷雳网桥。取不到网卡时列表为空，不放行。
    /// 不能只看第一块：包从 A 网卡进来、发往 B 网卡的地址时，系统列出 [B, A]，第一块是地址所属的网卡。
    static func isThunderboltBridge(only names: [String]) -> Bool {
        !names.isEmpty && names.allSatisfy(isThunderboltBridge)
    }

    /// 监听和连接都必须指明网卡，所以没有默认值。
    static func tcpParameters(requiredInterface: NWInterface) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3
        tcp.connectionTimeout = 3
        let params = NWParameters(tls: nil, tcp: tcp)
        params.serviceClass = .interactiveVideo
        params.requiredInterface = requiredInterface
        return params
    }

    /// 连接涉及的全部网卡（拿不到返回空）
    static func interfaceNames(of connection: NWConnection) -> [String] {
        connection.currentPath?.availableInterfaces.map(\.name) ?? []
    }
}

/// 一块网卡此刻的序号和地址。系统按序号比对收到包的网卡，所以序号或地址变了，绑在上面的监听要重建。
struct InterfaceLink: Equatable {
    let interface: NWInterface
    let addresses: [String]

    /// 网卡不存在返回 nil。NWPathMonitor 不报告 bridge0，所以按名字直接取。
    static func find(_ name: String) -> InterfaceLink? {
        guard let interface = IPv6Address("fe80::1%\(name)")?.interface else { return nil }
        var addresses: [String] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let entry = entry?.pointee, String(cString: entry.ifa_name) == name, let address = entry.ifa_addr,
                  [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            addresses.append(String(cString: host))
        }
        return InterfaceLink(interface: interface, addresses: addresses.sorted())
    }
}

/// 控制消息，固定 32 字节，和视频帧头一样长，接收端先读 32 字节再按 magic 分流。
///   magic u32 "ADC1" | type u8 | pad 3 | a u64 | b u64 | pad 8
struct ControlMessage {
    enum Capability {
        static let rawNV12: UInt64 = 1 << 2
        static let overlays: UInt64 = 1 << 1
        static let hevc444: UInt64 = 1 << 0
    }

    enum Kind: UInt8 {
        /// 接收端 → 发送端：请补一个关键帧
        case requestKeyframe = 1
        /// 接收端 → 发送端：a = 接收端时间
        case ping = 2
        /// 发送端 → 接收端：a = 原样带回的接收端时间，b = 发送端时间
        case pong = 3
        /// 接收端 → 发送端，连上后第一条：a = 能力位（bit0 = 能硬件解 HEVC 4:4:4，bit1 = 支持叠加，bit2 = ADR1）
        case hello = 4
        /// Receiver 已向显示层提交，a = 流代号，b = 帧号
        case rawPresented = 5
    }

    static let magic: UInt32 = 0x4144_4331  // "ADC1"
    static let size = 32

    var kind: Kind
    var a: UInt64 = 0
    var b: UInt64 = 0

    func encoded() -> Data {
        var d = Data(capacity: Self.size)
        d.appendBE(Self.magic)
        d.append(kind.rawValue)
        d.append(contentsOf: [0, 0, 0])
        d.appendBE(a)
        d.appendBE(b)
        d.append(contentsOf: [UInt8](repeating: 0, count: 8))
        return d
    }

    init(kind: Kind, a: UInt64 = 0, b: UInt64 = 0) {
        self.kind = kind; self.a = a; self.b = b
    }

    init?(_ d: Data) {
        guard d.count >= Self.size else { return nil }
        var r = ByteReader(d)
        guard r.readBE(UInt32.self) == Self.magic, let k = Kind(rawValue: r.readU8()) else { return nil }
        _ = r.readU8(); _ = r.readU8(); _ = r.readU8()
        kind = k
        a = r.readBE(UInt64.self)
        b = r.readBE(UInt64.self)
    }

    static func isControl(_ header: Data) -> Bool {
        guard header.count >= 4 else { return false }
        var r = ByteReader(header)
        return r.readBE(UInt32.self) == magic
    }
}

/// 从 NWConnection 连续读取：32 字节头 → 控制消息，或帧头 + payload。
final class MessageReader {
    enum Message {
        case control(ControlMessage)
        case input(InputEvent)
        case raw(RawFrame, Data)
        case overlay(OverlayHeader, Data)
        case frame(EncodedFrame, wireBytes: Int)
    }

    private let connection: NWConnection
    private let acceptsRaw: Bool
    private let onMessage: (Message) -> Void
    private let onClose: (Error?) -> Void

    init(connection: NWConnection, acceptsRaw: Bool = false, onMessage: @escaping (Message) -> Void, onClose: @escaping (Error?) -> Void) {
        self.acceptsRaw = acceptsRaw
        self.connection = connection
        self.onMessage = onMessage
        self.onClose = onClose
    }

    func start() { readHeader() }

    private func readHeader() {
        let size = WireFormat.headerSize
        connection.receive(minimumIncompleteLength: size, maximumLength: size) { [weak self] data, _, done, error in
            guard let self else { return }
            guard let data, data.count == size, error == nil else {
                self.onClose(error)
                return
            }
            if ControlMessage.isControl(data) {
                if let msg = ControlMessage(data) { self.onMessage(.control(msg)) }
                self.readHeader()
            } else if InputEvent.isInput(data) {
                if let ev = InputEvent(data) { self.onMessage(.input(ev)) }
                self.readHeader()
            } else if self.acceptsRaw, let raw = RawFrame.parse(data) {
                self.readRaw(raw)
                return
            } else if let overlay = OverlayHeader.parse(data) {
                self.readOverlay(overlay)
            } else if let header = FrameHeader(data) {
                self.readPayload(header)
            } else {
                self.onClose(NSError(domain: "LendScreen", code: 2,
                                     userInfo: [NSLocalizedDescriptionKey: "收到无法识别的数据，断开"]))
            }
            if done { self.onClose(nil) }
        }
    }

    private func readRaw(_ header: RawFrame) {
        connection.receive(minimumIncompleteLength: RawFrame.size, maximumLength: RawFrame.size) {
            [weak self] data, _, done, error in
            guard let self else { return }
            guard let data, data.count == RawFrame.size, error == nil else { self.onClose(error); return }
            self.onMessage(.raw(header, data))
            if done { self.onClose(nil) } else { self.readHeader() }
        }
    }

    private func readOverlay(_ header: OverlayHeader) {
        let n = header.wireCount
        guard n > 0 else {
            onMessage(.overlay(header, Data()))
            readHeader()
            return
        }
        connection.receive(minimumIncompleteLength: n, maximumLength: n) { [weak self] data, _, done, error in
            guard let self else { return }
            guard let data, data.count == n, error == nil else { self.onClose(error); return }
            guard let rgba = header.unpack(data) else { self.onClose(nil); return }
            self.onMessage(.overlay(header, rgba))
            if done { self.onClose(nil) } else { self.readHeader() }
        }
    }

    private func readPayload(_ header: FrameHeader) {
        let len = Int(header.payloadLength)
        guard len > 0 else { readHeader(); return }
        connection.receive(minimumIncompleteLength: len, maximumLength: len) { [weak self] data, _, _, error in
            guard let self else { return }
            guard let data, data.count == len, error == nil else {
                self.onClose(error)
                return
            }
            if let frame = EncodedFrame(header: header, payload: data) {
                self.onMessage(.frame(frame, wireBytes: WireFormat.headerSize + len))
            }
            self.readHeader()
        }
    }
}
