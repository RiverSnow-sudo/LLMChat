import Foundation
import WatchConnectivity
#if os(watchOS)
let syncSide = "watch"
#else
let syncSide = "phone"
#endif
private let kSender = "sender"
private let kConversations = "conversations"
private let kProviders = "providers"
private let kSettings = "settings"
@MainActor
final class SyncManager: NSObject, ObservableObject {
    static let shared = SyncManager()
    var onReceiveConversations: (([Conversation]) -> Void)?
    var onReceiveProviders: (([ProviderConfig]) -> Void)?
    var onReceiveSettings: ((AppSettings) -> Void)?
    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }
    private func encode<T: Encodable>(_ value: T) -> Data? {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return try? e.encode(value)
    }
    func sendConversations(_ list: [Conversation]) {
        guard let data = encode(list) else { return }
        send([kConversations: data])
    }
    func sendProviders(_ list: [ProviderConfig]) {
        guard let data = encode(list) else { return }
        send([kProviders: data])
    }
    func sendSettings(_ settings: AppSettings) {
        guard let data = encode(settings) else { return }
        send([kSettings: data])
    }
    private func send(_ payload: [String: Any]) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        var p = payload
        p[kSender] = syncSide
        session.transferUserInfo(p)
    }
}
extension SyncManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) { }
    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) { }
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
    nonisolated func session(_ session: WCSession,
                             didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let sender = userInfo[kSender] as? String, sender != syncSide else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = userInfo[kConversations] as? Data,
           let list = try? dec.decode([Conversation].self, from: data) {
            Task { @MainActor in self.onReceiveConversations?(list) }
        }
        if let data = userInfo[kProviders] as? Data,
           let list = try? dec.decode([ProviderConfig].self, from: data) {
            Task { @MainActor in self.onReceiveProviders?(list) }
        }
        if let data = userInfo[kSettings] as? Data,
           let settings = try? dec.decode(AppSettings.self, from: data) {
            Task { @MainActor in self.onReceiveSettings?(settings) }
        }
    }
}
