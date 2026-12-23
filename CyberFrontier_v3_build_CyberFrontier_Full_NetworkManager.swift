import Foundation
import Combine

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case joining
    case connected
    case reconnecting

    var displayText: String {
        switch self {
        case .disconnected: return "未连接"
        case .connecting: return "连接中..."
        case .joining: return "加入房间..."
        case .connected: return "已连接"
        case .reconnecting: return "重连中..."
        }
    }
}

struct PeerSummary: Identifiable, Equatable {
    let id: String
    var name: String
    var hp: Float
    var maxHp: Float
    var alive: Bool
    var weaponSkinID: String
    var mechSkinID: String
    var lastSeen: TimeInterval
}

final class NetworkManager: NSObject, ObservableObject {
    static let shared = NetworkManager()

    // Base64 decoded endpoint host: https://ezkdwhkcynbdziotljus.supabase.co
    // Note: corrected single-character typo from user snippet so host matches the live Supabase project URL.
    private let baseServiceURL: String
    // Publishable client credential assembled by two-part concatenation
    private let clientCredential: String

    @Published private(set) var connectionState: ConnectionState = .disconnected
    @Published private(set) var currentRoomCode: String = ""
    @Published private(set) var activeMode: MultiplayerMode = .pvp
    @Published private(set) var peerSummaries: [PeerSummary] = []
    @Published private(set) var lastErrorMessage: String? = nil

    var isConnected: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _isConnected
    }

    /// Unique session identity so two devices never collide on a hardcoded "LOCAL" ID.
    let localPlayerID: String = UUID().uuidString

    /// Thread-safe callback invoked when a Phoenix broadcast event arrives from the server.
    var onGameEvent: ((String, [String: Any]) -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return _onGameEvent
        }
        set {
            stateLock.lock()
            _onGameEvent = newValue
            stateLock.unlock()
        }
    }

    private let stateLock = NSLock()
    private var _onGameEvent: ((String, [String: Any]) -> Void)?
    private var _webSocketTask: URLSessionWebSocketTask?
    private var _wantsConnection: Bool = false
    private var _isConnected: Bool = false
    private var _currentRoomCode: String = ""
    private var _messageRef: Int = 1
    private var _joinRef: Int = 0
    private var _reconnectAttempts: Int = 0
    private var _reconnectWorkItem: DispatchWorkItem?
    private var _connectionGeneration: UInt64 = 0

    private var urlSession: URLSession?
    // Main-thread-only timers
    private var heartbeatTimer: Timer?
    private var stalePeerTimer: Timer?

    private let peersLock = NSLock()
    private var internalPeers: [String: PeerSummary] = [:]

    private override init() {
        let encodedHost = "aHR0cHM6Ly9lemtkd2hrY3luYmR6aW90bGp1cy5zdXBhYmFzZS5jbw=="
        let decoded = Data(base64Encoded: encodedHost).flatMap { String(data: $0, encoding: .utf8) }
        self.baseServiceURL = decoded ?? "https://ezkdwhkcynbdziotljus.supabase.co"
        self.clientCredential = "sb_publishable_" + "3LnvncoNpYgiZ6YT65dHJg_pVfWP-eC"
        super.init()

        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    static func generateRandomRoomCode(length: Int = 5) -> String {
        let clamped = max(4, min(6, length))
        let lower = Int(pow(10.0, Double(clamped - 1)))
        let upper = Int(pow(10.0, Double(clamped))) - 1
        return String(Int.random(in: lower...upper))
    }

    private func buildWebSocketURL() -> URL? {
        guard let parsed = URL(string: baseServiceURL), let host = parsed.host else {
            return nil
        }
        let wsString = "wss://\(host)/realtime/v1/websocket?apikey=\(clientCredential)&vsn=1.0.0"
        return URL(string: wsString)
    }

    private func isGenerationActive(_ generation: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _wantsConnection && _connectionGeneration == generation
    }

    func connect(roomCode: String, mode: MultiplayerMode) {
        let sanitized = roomCode.filter { $0.isNumber }
        guard sanitized.count >= 4 && sanitized.count <= 6 else {
            DispatchQueue.main.async {
                self.lastErrorMessage = "房间号必须为 4~6 位数字"
                self.connectionState = .disconnected
            }
            return
        }

        disconnect(sendLeaveEvent: false)

        stateLock.lock()
        _wantsConnection = true
        _isConnected = false
        _reconnectAttempts = 0
        _currentRoomCode = sanitized
        _connectionGeneration &+= 1
        let gen = _connectionGeneration
        stateLock.unlock()

        DispatchQueue.main.async {
            guard self.isGenerationActive(gen) else { return }
            self.currentRoomCode = sanitized
            self.activeMode = mode
            self.lastErrorMessage = nil
            self.connectionState = .connecting
            self.startStalePeerMonitor(generation: gen)
        }

        openSocket(for: sanitized, isReconnect: false, generation: gen)
    }

    private func openSocket(for roomCode: String, isReconnect: Bool, generation: UInt64) {
        guard let wsURL = buildWebSocketURL(), let session = urlSession else {
            stateLock.lock()
            let stillCurrent = _wantsConnection && _connectionGeneration == generation
            if stillCurrent {
                _wantsConnection = false
                _isConnected = false
            }
            stateLock.unlock()
            if stillCurrent {
                DispatchQueue.main.async {
                    self.lastErrorMessage = "无法构建联机服务地址"
                    self.connectionState = .disconnected
                }
            }
            return
        }

        var request = URLRequest(url: wsURL)
        request.timeoutInterval = 15

        let task = session.webSocketTask(with: request)

        stateLock.lock()
        guard _wantsConnection && _connectionGeneration == generation else {
            stateLock.unlock()
            task.cancel(with: .normalClosure, reason: nil)
            return
        }
        let previousTask = _webSocketTask
        _webSocketTask = task
        _isConnected = false
        stateLock.unlock()

        previousTask?.cancel(with: .goingAway, reason: nil)

        DispatchQueue.main.async {
            guard self.isGenerationActive(generation) else { return }
            self.connectionState = isReconnect ? .reconnecting : .connecting
        }

        task.resume()
        listenForMessages(task: task, roomCode: roomCode, generation: generation)
    }

    func disconnect(sendLeaveEvent: Bool = true) {
        stateLock.lock()
        let taskToCancel = _webSocketTask
        let roomToLeave = _currentRoomCode
        let wasConnected = _isConnected
        let workToCancel = _reconnectWorkItem
        let leaveRef = nextRefLocked()
        let leaveChannelRef = nextRefLocked()
        _wantsConnection = false
        _isConnected = false
        _currentRoomCode = ""
        _webSocketTask = nil
        _reconnectWorkItem = nil
        _reconnectAttempts = 0
        _joinRef = 0
        _connectionGeneration &+= 1
        stateLock.unlock()

        workToCancel?.cancel()
        stopTimers()

        if let task = taskToCancel {
            if sendLeaveEvent && wasConnected && !roomToLeave.isEmpty {
                let topic = "realtime:room_\(roomToLeave)"
                let leaveBroadcastPacket: [String: Any] = [
                    "topic": topic,
                    "event": "broadcast",
                    "payload": [
                        "type": "broadcast",
                        "event": "leave",
                        "payload": ["id": localPlayerID]
                    ],
                    "ref": String(leaveRef)
                ]
                let leaveChannelPacket: [String: Any] = [
                    "topic": topic,
                    "event": "phx_leave",
                    "payload": [:],
                    "ref": String(leaveChannelRef)
                ]
                flushAndCancel(task: task, packets: [leaveBroadcastPacket, leaveChannelPacket])
            } else {
                task.cancel(with: .normalClosure, reason: nil)
            }
        }

        peersLock.lock()
        internalPeers.removeAll()
        peersLock.unlock()

        DispatchQueue.main.async {
            self.connectionState = .disconnected
            self.currentRoomCode = ""
            self.peerSummaries = []
        }
    }

    private func flushAndCancel(task: URLSessionWebSocketTask, packets: [[String: Any]]) {
        let texts = packets.compactMap { dict -> String? in
            guard let data = try? JSONSerialization.data(withJSONObject: dict, options: []) else { return nil }
            return String(data: data, encoding: .utf8)
        }
        guard !texts.isEmpty else {
            task.cancel(with: .normalClosure, reason: nil)
            return
        }

        let lock = NSLock()
        var didCancel = false
        let cancelOnce: () -> Void = {
            lock.lock()
            let shouldCancel = !didCancel
            didCancel = true
            lock.unlock()
            if shouldCancel {
                task.cancel(with: .normalClosure, reason: nil)
            }
        }

        let group = DispatchGroup()
        for text in texts {
            group.enter()
            task.send(.string(text)) { _ in
                group.leave()
            }
        }
        group.notify(queue: .global(qos: .utility)) {
            cancelOnce()
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.35) {
            cancelOnce()
        }
    }

    private func stopTimers() {
        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
            self.heartbeatTimer = nil
            self.stalePeerTimer?.invalidate()
            self.stalePeerTimer = nil
        }
    }

    private func startHeartbeatTimer(generation: UInt64, task: URLSessionWebSocketTask) {
        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
            self.heartbeatTimer = nil
            guard self.isGenerationActive(generation) else { return }
            self.heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 25.0, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                self.stateLock.lock()
                let active = self._wantsConnection && self._connectionGeneration == generation && self._webSocketTask === task
                self.stateLock.unlock()
                if active {
                    self.sendHeartbeat(task: task, generation: generation)
                }
            }
            if let timer = self.heartbeatTimer {
                RunLoop.main.add(timer, forMode: .common)
            }
        }
    }

    private func startStalePeerMonitor(generation: UInt64) {
        DispatchQueue.main.async {
            self.stalePeerTimer?.invalidate()
            self.stalePeerTimer = nil
            guard self.isGenerationActive(generation) else { return }
            self.stalePeerTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                guard let self = self, self.isGenerationActive(generation) else { return }
                self.pruneStalePeers()
            }
            if let timer = self.stalePeerTimer {
                RunLoop.main.add(timer, forMode: .common)
            }
        }
    }

    private func pruneStalePeers() {
        let now = Date().timeIntervalSince1970
        peersLock.lock()
        let before = internalPeers.count
        internalPeers = internalPeers.filter { (_, peer) in (now - peer.lastSeen) < 6.0 }
        let removedAny = internalPeers.count != before
        let snapshot = Array(internalPeers.values).sorted { $0.id < $1.id }
        peersLock.unlock()

        if removedAny || peerSummaries != snapshot {
            DispatchQueue.main.async {
                self.peerSummaries = snapshot
            }
        }
    }

    // Caller must hold stateLock.
    private func nextRefLocked() -> Int {
        let r = _messageRef
        _messageRef &+= 1
        return r
    }

    private func sendJSON(_ dictionary: [String: Any], task: URLSessionWebSocketTask, generation: UInt64) {
        guard let data = try? JSONSerialization.data(withJSONObject: dictionary, options: []),
              let jsonText = String(data: data, encoding: .utf8) else {
            return
        }
        task.send(.string(jsonText)) { [weak self] error in
            if let error = error {
                self?.handleSocketFailure(reason: error.localizedDescription, failedTask: task, generation: generation)
            }
        }
    }

    private func sendJoinChannel(roomCode: String, task: URLSessionWebSocketTask, generation: UInt64) {
        stateLock.lock()
        guard _wantsConnection && _connectionGeneration == generation && _webSocketTask === task else {
            stateLock.unlock()
            return
        }
        let ref = nextRefLocked()
        _joinRef = ref
        stateLock.unlock()

        let topic = "realtime:room_\(roomCode)"
        let packet: [String: Any] = [
            "topic": topic,
            "event": "phx_join",
            "payload": [
                "config": [
                    "broadcast": ["self": false]
                ]
            ],
            "ref": String(ref)
        ]
        DispatchQueue.main.async {
            guard self.isGenerationActive(generation) else { return }
            self.connectionState = .joining
        }
        sendJSON(packet, task: task, generation: generation)
    }

    private func sendHeartbeat(task: URLSessionWebSocketTask, generation: UInt64) {
        stateLock.lock()
        guard _wantsConnection && _connectionGeneration == generation && _webSocketTask === task else {
            stateLock.unlock()
            return
        }
        let ref = nextRefLocked()
        stateLock.unlock()

        let packet: [String: Any] = [
            "topic": "phoenix",
            "event": "heartbeat",
            "payload": [:],
            "ref": String(ref)
        ]
        sendJSON(packet, task: task, generation: generation)
    }

    func broadcast(event: String, payload: [String: Any]) {
        stateLock.lock()
        guard _isConnected, !_currentRoomCode.isEmpty, let task = _webSocketTask else {
            stateLock.unlock()
            return
        }
        let room = _currentRoomCode
        let gen = _connectionGeneration
        let ref = nextRefLocked()
        stateLock.unlock()

        let topic = "realtime:room_\(room)"
        let packet: [String: Any] = [
            "topic": topic,
            "event": "broadcast",
            "payload": [
                "type": "broadcast",
                "event": event,
                "payload": payload
            ],
            "ref": String(ref)
        ]
        sendJSON(packet, task: task, generation: gen)
    }

    private func listenForMessages(task: URLSessionWebSocketTask, roomCode: String, generation: UInt64) {
        task.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure(let error):
                self.handleSocketFailure(reason: error.localizedDescription, failedTask: task, generation: generation)
            case .success(let message):
                switch message {
                case .string(let text):
                    self.handleIncomingText(text, roomCode: roomCode, task: task, generation: generation)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        self.handleIncomingText(text, roomCode: roomCode, task: task, generation: generation)
                    }
                @unknown default:
                    break
                }
                self.stateLock.lock()
                let keepListening = self._wantsConnection && self._connectionGeneration == generation && self._webSocketTask === task
                self.stateLock.unlock()
                if keepListening {
                    self.listenForMessages(task: task, roomCode: roomCode, generation: generation)
                }
            }
        }
    }

    private func handleIncomingText(_ text: String, roomCode: String, task: URLSessionWebSocketTask, generation: UInt64) {
        stateLock.lock()
        let isCurrent = _wantsConnection && _connectionGeneration == generation && _webSocketTask === task
        let expectedJoinRef = _joinRef
        let callback = _onGameEvent
        stateLock.unlock()
        guard isCurrent else { return }

        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
              let event = json["event"] as? String else {
            return
        }

        let topic = json["topic"] as? String ?? ""
        let refString = (json["ref"] as? String) ?? (json["ref"] as? NSNumber).map { $0.stringValue } ?? ""
        let payload = json["payload"] as? [String: Any] ?? [:]

        if event == "phx_reply" && topic == "realtime:room_\(roomCode)" {
            let status = payload["status"] as? String ?? ""
            if expectedJoinRef > 0 && refString == String(expectedJoinRef) {
                if status == "ok" {
                    stateLock.lock()
                    let stillCurrent = _wantsConnection && _connectionGeneration == generation && _webSocketTask === task
                    if stillCurrent {
                        _isConnected = true
                        _reconnectAttempts = 0
                    }
                    stateLock.unlock()
                    if stillCurrent {
                        DispatchQueue.main.async {
                            guard self.isGenerationActive(generation) else { return }
                            self.connectionState = .connected
                            self.lastErrorMessage = nil
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        guard self.isGenerationActive(generation) else { return }
                        self.lastErrorMessage = "加入房间被拒绝，请重试"
                    }
                }
            }
            return
        }

        if event == "phx_error" || event == "phx_close" {
            handleSocketFailure(reason: "频道连接已断开", failedTask: task, generation: generation)
            return
        }

        if event == "broadcast" {
            let innerEvent = payload["event"] as? String ?? ""
            let innerPayload = payload["payload"] as? [String: Any] ?? [:]

            if let senderID = innerPayload["id"] as? String, senderID == localPlayerID {
                return
            }

            if innerEvent == "state", let peerID = innerPayload["id"] as? String {
                updatePeerSummary(id: peerID, payload: innerPayload, generation: generation)
            } else if innerEvent == "leave", let peerID = innerPayload["id"] as? String {
                removePeerSummary(id: peerID, generation: generation)
            }

            callback?(innerEvent, innerPayload)
        }
    }

    private func updatePeerSummary(id: String, payload: [String: Any], generation: UInt64) {
        let now = Date().timeIntervalSince1970
        let name = payload["name"] as? String ?? "PLAYER"
        let hp = Self.asFloat(payload["hp"]) ?? 100
        let maxHp = Self.asFloat(payload["maxHp"]) ?? 100
        let alive = Self.asBool(payload["alive"]) ?? (hp > 0)
        let ws = payload["ws"] as? String ?? "default_neon"
        let ms = payload["ms"] as? String ?? "default_cobalt"

        peersLock.lock()
        internalPeers[id] = PeerSummary(
            id: id,
            name: name,
            hp: hp,
            maxHp: max(1, maxHp),
            alive: alive,
            weaponSkinID: ws,
            mechSkinID: ms,
            lastSeen: now
        )
        let snapshot = Array(internalPeers.values).sorted { $0.id < $1.id }
        peersLock.unlock()

        DispatchQueue.main.async {
            guard self.isGenerationActive(generation) else { return }
            self.peerSummaries = snapshot
        }
    }

    private func removePeerSummary(id: String, generation: UInt64) {
        peersLock.lock()
        internalPeers.removeValue(forKey: id)
        let snapshot = Array(internalPeers.values).sorted { $0.id < $1.id }
        peersLock.unlock()

        DispatchQueue.main.async {
            guard self.isGenerationActive(generation) else { return }
            self.peerSummaries = snapshot
        }
    }

    func activePeerIDsSnapshot() -> [String] {
        peersLock.lock()
        defer { peersLock.unlock() }
        return Array(internalPeers.keys)
    }

    private func handleSocketFailure(reason: String, failedTask: URLSessionWebSocketTask, generation: UInt64) {
        stateLock.lock()
        guard _wantsConnection && _connectionGeneration == generation && _webSocketTask === failedTask else {
            stateLock.unlock()
            return
        }
        _webSocketTask = nil
        _isConnected = false
        _joinRef = 0
        let previousWork = _reconnectWorkItem
        _reconnectAttempts += 1
        let delay = min(5.0, Double(_reconnectAttempts) * 1.2)
        let room = _currentRoomCode

        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            guard self.isGenerationActive(generation), !room.isEmpty else { return }
            self.openSocket(for: room, isReconnect: true, generation: generation)
        }
        _reconnectWorkItem = work
        stateLock.unlock()

        previousWork?.cancel()
        failedTask.cancel(with: .goingAway, reason: nil)

        DispatchQueue.main.async {
            self.heartbeatTimer?.invalidate()
            self.heartbeatTimer = nil
            guard self.isGenerationActive(generation) else { return }
            self.lastErrorMessage = reason
            self.connectionState = .reconnecting
        }

        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: work)
    }

    // Safe JSON number converters (avoids `as? Float` returning nil for NSNumber/Double)
    static func asFloat(_ value: Any?) -> Float? {
        if let n = value as? NSNumber { return n.floatValue }
        if let d = value as? Double { return Float(d) }
        if let f = value as? Float { return f }
        if let i = value as? Int { return Float(i) }
        return nil
    }

    static func asInt(_ value: Any?) -> Int? {
        if let n = value as? NSNumber { return n.intValue }
        if let i = value as? Int { return i }
        if let d = value as? Double { return Int(d) }
        return nil
    }

    static func asBool(_ value: Any?) -> Bool? {
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        return nil
    }
}

extension NetworkManager: URLSessionWebSocketDelegate {
    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        stateLock.lock()
        guard _wantsConnection && _webSocketTask === webSocketTask else {
            stateLock.unlock()
            return
        }
        let gen = _connectionGeneration
        let room = _currentRoomCode
        stateLock.unlock()

        startHeartbeatTimer(generation: gen, task: webSocketTask)
        if !room.isEmpty {
            sendJoinChannel(roomCode: room, task: webSocketTask, generation: gen)
        }
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        stateLock.lock()
        guard _wantsConnection && _webSocketTask === webSocketTask else {
            stateLock.unlock()
            return
        }
        let gen = _connectionGeneration
        stateLock.unlock()

        handleSocketFailure(reason: "服务器关闭了连接", failedTask: webSocketTask, generation: gen)
    }
}
