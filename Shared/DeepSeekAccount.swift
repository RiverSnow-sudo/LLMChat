import Foundation
import Combine
import CryptoKit
import Network

struct DeepSeekProfile: Codable, Equatable {
    var name: String?
    var phone: String?
    var avatarURL: String?
}

@MainActor
final class DeepSeekAccountManager: ObservableObject {
    static let shared = DeepSeekAccountManager()
    @Published var isSigningIn = false
    @Published var status = ""
    @Published var authorizeURL: URL?
    @Published var profile: DeepSeekProfile?
    @Published var balance: String?
    var onToken: ((String) -> Void)?

    private let profileCacheKey = "deepSeekProfileCache"

    init() {
        if let s = UserDefaults.standard.string(forKey: profileCacheKey),
           let d = s.data(using: .utf8),
           let p = try? JSONDecoder().decode(DeepSeekProfile.self, from: d) {
            profile = p
        }
    }

    func refresh(token: String) {
        guard !token.isEmpty else { return }
        Task {
            await fetchProfile(token: token)
            await fetchBalance(token: token)
        }
    }

    func fetchProfile(token: String) async {
        guard let url = URL(string: "\(issuer)/auth-api/v0/users/current") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 20
        applyClientHeaders(&req)
        req.setValue(token, forHTTPHeaderField: "x-dsh-auth-token")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else { return }
            let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            let dataObj = obj["data"] as? [String: Any] ?? obj
            let biz = dataObj["biz_data"] as? [String: Any] ?? dataObj
            let idProfile = biz["id_profile"] as? [String: Any] ?? biz
            let avatar = Self.stringValue(idProfile["picture"]) ?? Self.stringValue(idProfile["avatar"])
                ?? Self.stringValue(biz["picture"]) ?? Self.stringValue(biz["avatar"])
                ?? Self.findString(in: obj, keys: ["picture", "avatar", "avatar_url", "avatarurl", "head_image"])
            let name = Self.stringValue(idProfile["name"]) ?? Self.stringValue(idProfile["nickname"])
                ?? Self.stringValue(biz["nickname"]) ?? Self.stringValue(biz["name"])
                ?? Self.stringValue(biz["username"]) ?? Self.stringValue(dataObj["name"])
            let phone = Self.stringValue(biz["mobile"]) ?? Self.stringValue(biz["phone"])
                ?? Self.stringValue(biz["phone_number"]) ?? Self.stringValue(dataObj["mobile"])
                ?? Self.stringValue(dataObj["phone"])
                ?? Self.findString(in: obj, keys: ["mobile", "phone", "phone_number"])
            let p = DeepSeekProfile(name: name, phone: phone, avatarURL: avatar)
            if p.name != nil || p.phone != nil || p.avatarURL != nil {
                profile = p
                if let d = try? JSONEncoder().encode(p), let str = String(data: d, encoding: .utf8) {
                    UserDefaults.standard.set(str, forKey: profileCacheKey)
                }
            }
        } catch { }
    }

    func fetchBalance(token: String) async {
        guard let url = URL(string: "\(issuer)/api/v0/users/get_user_summary") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 20
        applyClientHeaders(&req)
        req.setValue(token, forHTTPHeaderField: "x-dsh-auth-token")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else { return }
            let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            if let raw = Self.findValue(in: obj, keyContains: "balance") {
                var value: Double?
                if let num = raw as? NSNumber {
                    value = num.doubleValue
                } else if let str = raw as? String {
                    let cleaned = str.replacingOccurrences(of: "¥", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    value = Double(cleaned)
                }
                if let v = value {
                    balance = String(format: "¥%.2f", v)
                } else if let str = raw as? String, !str.isEmpty {
                    balance = str.hasPrefix("¥") ? str : "¥\(str)"
                }
            }
        } catch { }
    }

    private static func stringValue(_ any: Any?) -> String? {
        if let s = any as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return nil
    }

    private static func findString(in obj: Any, keys: [String]) -> String? {
        let wanted = Set(keys.map { $0.lowercased() })
        if let dict = obj as? [String: Any] {
            for (k, v) in dict where wanted.contains(k.lowercased()) {
                if let s = stringValue(v), s != "0", s != "1" { return s }
            }
            for v in dict.values {
                if let found = findString(in: v, keys: keys) { return found }
            }
        } else if let arr = obj as? [Any] {
            for v in arr {
                if let found = findString(in: v, keys: keys) { return found }
            }
        }
        return nil
    }

    private static func findValue(in obj: Any, keyContains: String) -> Any? {
        if let dict = obj as? [String: Any] {
            for (k, v) in dict where k.lowercased().contains(keyContains) {
                if let s = stringValue(v), !s.isEmpty { return s }
                if let n = v as? NSNumber { return n }
            }
            for v in dict.values {
                if let found = findValue(in: v, keyContains: keyContains) { return found }
            }
        } else if let arr = obj as? [Any] {
            for v in arr {
                if let found = findValue(in: v, keyContains: keyContains) { return found }
            }
        }
        return nil
    }

    private let issuer = "https://platform.deepseek.com"
    private var listener: NWListener?
    private var state = ""
    private var verifier = ""
    private var port: UInt16 = 0
    private var redirectURI = ""
    private var deviceID = ""
    private var pending = false

    func startSignIn() {
        guard !isSigningIn else { return }
        isSigningIn = true
        status = "正在准备登录…"
        authorizeURL = nil
        state = Self.randomBase64URL(32)
        verifier = Self.randomBase64URL(32)
        deviceID = Self.deviceID()
        do {
            let params = NWParameters.tcp
            let listener = try NWListener(using: params, on: .any)
            self.listener = listener
            listener.stateUpdateHandler = { [weak self] newState in
                Task { @MainActor in
                    guard let self else { return }
                    switch newState {
                    case .ready:
                        if let p = listener.port?.rawValue {
                            self.port = p
                            self.redirectURI = "http://127.0.0.1:\(p)/oauth/callback"
                            self.requestAuthInit()
                        }
                    case .failed(_):
                        self.fail("本地回调服务启动失败")
                    default:
                        break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                Task { @MainActor in
                    self?.handle(conn: conn)
                }
            }
            listener.start(queue: .main)
        } catch {
            fail("无法启动登录服务：\(error.localizedDescription)")
        }
    }

    func cancelSignIn() {
        listener?.cancel()
        listener = nil
        isSigningIn = false
        status = ""
        authorizeURL = nil
    }

    func signOut(token: String) {
        guard let url = URL(string: "\(issuer)/auth-api/v0/users/logout") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue(token, forHTTPHeaderField: "x-dsh-auth-token")
        Task {
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    private func fail(_ message: String) {
        status = message
        isSigningIn = false
        authorizeURL = nil
        listener?.cancel()
        listener = nil
    }

    private func requestAuthInit() {
        status = "正在打开登录页面…"
        let challenge = Self.sha256Base64URL(verifier)
        let body: [String: Any] = [
            "code_challenge": challenge,
            "code_challenge_method": "S256",
            "state": state,
            "redirect_uri": redirectURI,
            "locale": "zh_CN",
            "login_source": "web"
        ]
        guard let url = URL(string: "\(issuer)/auth-api/v0/dsh/auth_init") else { fail("登录地址无效"); return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyClientHeaders(&req)
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        Task {
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    self.fail("登录初始化失败")
                    return
                }
                let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                let biz = self.bizData(obj)
                guard let authStr = biz["authorize_url"] as? String, let authURL = URL(string: authStr) else {
                    self.fail("登录初始化返回异常")
                    return
                }
                self.status = "等待浏览器登录…"
                self.authorizeURL = authURL
            } catch {
                self.fail("登录失败：\(error.localizedDescription)")
            }
        }
    }

    private func handle(conn: NWConnection) {
        conn.start(queue: .main)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            Task { @MainActor in
                guard let self, let data, let text = String(data: data, encoding: .utf8) else {
                    conn.cancel()
                    return
                }
                self.handleRequest(text, conn: conn)
            }
        }
    }

    private func handleRequest(_ text: String, conn: NWConnection) {
        guard let line = text.components(separatedBy: "\r\n").first else { conn.cancel(); return }
        let parts = line.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" else {
            respond(conn, 400)
            return
        }
        let target = String(parts[1])
        let pathPart = target.split(separator: "?").first.map(String.init) ?? ""
        let queryPart = target.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
        var comps = URLComponents()
        comps.query = queryPart
        let items = comps.queryItems ?? []
        let code = items.first(where: { $0.name == "code" })?.value
        let st = items.first(where: { $0.name == "state" })?.value
        guard pathPart == "/oauth/callback", let code, !code.isEmpty, st == state else {
            respond(conn, 400)
            return
        }
        respond(conn, 200)
        listener?.cancel()
        listener = nil
        status = "正在完成登录…"
        exchange(code: code)
    }

    private func respond(_ conn: NWConnection, _ code: Int) {
        let body = code == 200
            ? "<!doctype html><meta charset=utf-8><title>登录成功</title><body style='font-family:-apple-system;padding:2em'><h2>登录成功</h2><p>请返回 LLMChat 继续使用。</p></body>"
            : "<!doctype html><meta charset=utf-8><title>登录失败</title><body><p>登录失败，请返回 LLMChat 重试。</p></body>"
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 \(code == 200 ? "200 OK" : "400 Bad Request")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(header.utf8) + bodyData, completion: .contentProcessed { _ in conn.cancel() })
    }

    private func exchange(code: String) {
        let body: [String: Any] = [
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirectURI,
            "device_id": deviceID,
            "device_model": "iPhone",
            "os_version": "iOS"
        ]
        guard let url = URL(string: "\(issuer)/auth-api/v0/dsh/auth_exchange") else { fail("登录地址无效"); return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyClientHeaders(&req)
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        Task {
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    self.fail("登录验证失败")
                    return
                }
                let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
                let biz = self.bizData(obj)
                guard let token = biz["token"] as? String, !token.isEmpty else {
                    self.fail("登录返回异常")
                    return
                }
                KeychainStore.save(token, key: "deepseekAccountToken")
                self.status = "已登录"
                self.isSigningIn = false
                self.authorizeURL = nil
                self.refresh(token: token)
                self.onToken?(token)
            } catch {
                self.fail("登录失败：\(error.localizedDescription)")
            }
        }
    }

    private func bizData(_ obj: [String: Any]) -> [String: Any] {
        let dataObj = obj["data"] as? [String: Any] ?? obj
        return dataObj["biz_data"] as? [String: Any] ?? dataObj
    }

    private func applyClientHeaders(_ req: inout URLRequest) {
        req.setValue("", forHTTPHeaderField: "x-client-bundle-id")
        req.setValue("web", forHTTPHeaderField: "x-client-platform")
        req.setValue("0.2.2", forHTTPHeaderField: "x-client-version")
        req.setValue("zh_CN", forHTTPHeaderField: "x-client-locale")
        req.setValue("\(TimeZone.current.secondsFromGMT())", forHTTPHeaderField: "x-client-timezone-offset")
    }

    private static func randomBase64URL(_ count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        for i in 0..<count { bytes[i] = UInt8.random(in: 0...255) }
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func sha256Base64URL(_ s: String) -> String {
        let digest = SHA256.hash(data: Data(s.utf8))
        return Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func deviceID() -> String {
        if let s = KeychainStore.load(key: "deepseekDeviceID") { return s }
        let id = UUID().uuidString
        KeychainStore.save(id, key: "deepseekDeviceID")
        return id
    }
}
