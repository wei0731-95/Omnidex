import Foundation
import Observation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

// MARK: - Firestore 資料結構

/// users/{uid}：訓練家公開資料
struct RemoteTrainer: Codable, Sendable, Identifiable {
    var uid: String
    var name: String
    var friendCode: String
    var level: Int
    var exp: Int
    var wins: Int
    var losses: Int
    var teamPower: Int
    var collected: Int
    var defenseTeam: [MonsterSnapshot]
    var updatedAt: Date
    /// 挑戰塔最高樓層（舊版資料沒有這個欄位）
    var towerBest: Int? = nil

    var id: String { uid }
}

/// users/{uid}/friends/{friendUid}
struct FriendLink: Codable, Sendable {
    var uid: String
    var addedAt: Date
    /// 誰按下「加入」的（舊資料沒有這個欄位）
    var addedBy: String?
}

/// users/{uid}/inbox/{id}：別人送來的卡
struct GiftItem: Codable, Sendable {
    var fromUid: String
    var fromName: String
    var monster: MonsterSnapshot
    /// 512px 插圖（JPEG base64）
    var art: String?
    var sentAt: Date
}

/// users/{uid}/feed/{id}：好友挑戰了你的防守隊伍
struct FeedItem: Codable, Sendable {
    var fromUid: String
    var fromName: String
    /// 挑戰者是否獲勝（從防守方角度看，false 代表你守住了）
    var challengerWon: Bool
    var challengerKOs: Int
    var defenderKOs: Int
    var report: String
    var createdAt: Date
}

enum CloudError: LocalizedError {
    case notConfigured, notSignedIn, friendCodeNotFound, cannotAddSelf, alreadyFriends

    var errorDescription: String? {
        switch self {
        case .notConfigured: String(localized: "尚未設定 Firebase（缺少 GoogleService-Info.plist）")
        case .notSignedIn: String(localized: "請先登入")
        case .friendCodeNotFound: String(localized: "找不到這個好友碼")
        case .cannotAddSelf: String(localized: "不能加自己為好友")
        case .alreadyFriends: String(localized: "你們已經是好友了")
        }
    }
}

// MARK: - 服務

@MainActor
@Observable
final class CloudService {
    static let shared = CloudService()

    private(set) var isConfigured = false
    private(set) var uid: String?
    private(set) var email: String?
    private(set) var displayName: String?
    /// 已經知道目前的登入狀態（啟動時 Firebase 需要一點時間還原）
    private(set) var authResolved = false

    @ObservationIgnored private var authHandle: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var listeners: [ListenerRegistration] = []

    var isSignedIn: Bool { uid != nil }

    /// Firebase 後台建立的資料庫 ID。這個專案的資料庫叫 `default`（不是預設的 `(default)`），
    /// 如果之後改用 `(default)`，把這裡改成 "(default)" 即可。
    static let databaseID = "default"

    private var db: Firestore { Firestore.firestore(database: Self.databaseID) }

    static var hasConfigFile: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    func configure() {
        guard !isConfigured else { return }
        guard Self.hasConfigFile else {
            authResolved = true
            return
        }
        FirebaseApp.configure()
        isConfigured = true
        // 已登入過的帳號在本機就有，不用等監聽器回呼（省下 0.3 秒左右的啟動等待）
        if let user = Auth.auth().currentUser {
            uid = user.uid
            email = user.email
            displayName = user.displayName
            authResolved = true
        }
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid
            let email = user?.email
            let name = user?.displayName
            Task { @MainActor in
                LaunchTimer.mark("auth resolved")
                self?.uid = uid
                self?.email = email
                self?.displayName = name
                self?.authResolved = true
            }
        }
    }

    // MARK: 帳號

    func signUp(email: String, password: String, name: String) async throws {
        guard isConfigured else { throw CloudError.notConfigured }
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        let change = result.user.createProfileChangeRequest()
        change.displayName = name
        try? await change.commitChanges()
        uid = result.user.uid
        self.email = result.user.email
        displayName = name
    }

    func signIn(email: String, password: String) async throws {
        guard isConfigured else { throw CloudError.notConfigured }
        let result = try await Auth.auth().signIn(withEmail: email, password: password)
        uid = result.user.uid
        self.email = result.user.email
        displayName = result.user.displayName
    }

    func sendPasswordReset(email: String) async throws {
        guard isConfigured else { throw CloudError.notConfigured }
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    func signOut() {
        stopListening()
        guard isConfigured else { return }
        try? Auth.auth().signOut()
        uid = nil
        email = nil
        displayName = nil
    }

    static func message(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: nsError.code) {
            switch code {
            case .invalidEmail: return String(localized: "Email 格式不正確")
            case .emailAlreadyInUse: return String(localized: "這個 Email 已經註冊過了，請直接登入")
            case .weakPassword: return String(localized: "密碼至少要 6 個字元")
            case .wrongPassword, .invalidCredential, .userNotFound: return String(localized: "Email 或密碼錯誤")
            case .networkError: return String(localized: "網路連線失敗，請稍後再試")
            case .tooManyRequests: return String(localized: "嘗試太多次了，請稍後再試")
            case .operationNotAllowed: return String(localized: "Firebase 尚未啟用「電子郵件/密碼」登入")
            default: break
            }
        }
        if let cloud = error as? CloudError { return cloud.localizedDescription }
        return error.localizedDescription
    }

    // MARK: 訓練家資料

    private func userRef(_ uid: String) -> DocumentReference { db.collection("users").document(uid) }

    func fetchTrainer(uid: String) async throws -> RemoteTrainer? {
        let snapshot = try await userRef(uid).getDocument()
        guard snapshot.exists else { return nil }
        return try snapshot.data(as: RemoteTrainer.self)
    }

    func saveTrainer(_ trainer: RemoteTrainer) async {
        guard isConfigured, let uid else { return }
        do {
            let data = try Firestore.Encoder().encode(trainer)
            try await userRef(uid).setData(data, merge: true)
        } catch {
            print("saveTrainer failed: \(error)")
        }
    }

    /// 取得一組沒人用過的好友碼並登記
    func claimFriendCode() async throws -> String {
        guard isConfigured, let uid else { throw CloudError.notSignedIn }
        for _ in 0..<12 {
            let code = String(format: "OMNI-%04d", Int.random(in: 1000...9999))
            let ref = db.collection("friendCodes").document(code)
            let snapshot = try await ref.getDocument()
            if !snapshot.exists {
                try await ref.setData(["uid": uid])
                return code
            }
        }
        let code = "OMNI-" + String(uid.prefix(6)).uppercased()
        try await db.collection("friendCodes").document(code).setData(["uid": uid])
        return code
    }

    // MARK: 公開圖鑑

    func pushMonster(_ snapshot: MonsterSnapshot) async {
        guard isConfigured, let uid else { return }
        do {
            let data = try Firestore.Encoder().encode(snapshot)
            try await userRef(uid).collection("monsters").document(snapshot.id).setData(data)
        } catch {
            print("pushMonster failed: \(error)")
        }
    }

    func deleteMonster(id: String) async {
        guard isConfigured, let uid else { return }
        try? await userRef(uid).collection("monsters").document(id).delete()
    }

    func fetchMonsters(of uid: String) async throws -> [MonsterSnapshot] {
        let snapshot = try await userRef(uid).collection("monsters").getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: MonsterSnapshot.self) }
            .sorted { $0.dexNumber < $1.dexNumber }
    }

    // MARK: 好友

    func addFriend(code rawCode: String) async throws -> RemoteTrainer {
        guard isConfigured, let uid else { throw CloudError.notSignedIn }
        let code = rawCode.uppercased().trimmingCharacters(in: .whitespaces)
        let normalized = code.hasPrefix("OMNI-") ? code : "OMNI-" + code
        let codeDoc = try await db.collection("friendCodes").document(normalized).getDocument()
        guard let friendUID = codeDoc.data()?["uid"] as? String else { throw CloudError.friendCodeNotFound }
        guard friendUID != uid else { throw CloudError.cannotAddSelf }
        let existing = try await userRef(uid).collection("friends").document(friendUID).getDocument()
        if existing.exists { throw CloudError.alreadyFriends }

        let now = Date()
        try await userRef(uid).collection("friends").document(friendUID).setData(try Firestore.Encoder().encode(FriendLink(uid: friendUID, addedAt: now, addedBy: uid)))
        try await userRef(friendUID).collection("friends").document(uid).setData(try Firestore.Encoder().encode(FriendLink(uid: uid, addedAt: now, addedBy: uid)))
        guard let trainer = try await fetchTrainer(uid: friendUID) else { throw CloudError.friendCodeNotFound }
        return trainer
    }

    func fetchFriends() async throws -> [RemoteTrainer] {
        guard isConfigured, let uid else { return [] }
        let links = try await userRef(uid).collection("friends").getDocuments()
        // 同時抓每位好友的資料，不用一個一個等
        let ids = links.documents.map(\.documentID)
        let result = await withTaskGroup(of: RemoteTrainer?.self) { group in
            for id in ids {
                group.addTask { try? await self.fetchTrainer(uid: id) }
            }
            var found: [RemoteTrainer] = []
            for await trainer in group {
                if let trainer { found.append(trainer) }
            }
            return found
        }
        return result.sorted { $0.name < $1.name }
    }

    func removeFriend(uid friendUID: String) async {
        guard isConfigured, let uid else { return }
        try? await userRef(uid).collection("friends").document(friendUID).delete()
        try? await userRef(friendUID).collection("friends").document(uid).delete()
    }

    // MARK: 送卡

    func sendGift(_ snapshot: MonsterSnapshot, art: String?, to friendUID: String, fromName: String) async throws {
        guard isConfigured, let uid else { throw CloudError.notSignedIn }
        let gift = GiftItem(fromUid: uid, fromName: fromName, monster: snapshot, art: art, sentAt: .now)
        let data = try Firestore.Encoder().encode(gift)
        try await userRef(friendUID).collection("inbox").addDocument(data: data)
        try? await userRef(uid).collection("monsters").document(snapshot.id).delete()
    }

    // MARK: 對戰動態

    func postFeed(_ item: FeedItem, to friendUID: String) async {
        guard isConfigured, isSignedIn else { return }
        do {
            let data = try Firestore.Encoder().encode(item)
            try await userRef(friendUID).collection("feed").addDocument(data: data)
        } catch {
            print("postFeed failed: \(error)")
        }
    }

    // MARK: 即時監聽（收卡、被挑戰）

    func startListening(
        onGift: @escaping @MainActor (GiftItem) -> Void,
        onFeed: @escaping @MainActor (FeedItem) -> Void,
        onFriendsChanged: @escaping @MainActor (_ newlyAddedBy: [String]) -> Void
    ) {
        guard isConfigured, let uid else { return }
        stopListening()
        let inbox = userRef(uid).collection("inbox").addSnapshotListener { snapshot, _ in
            guard let snapshot else { return }
            for change in snapshot.documentChanges where change.type == .added {
                let document = change.document
                guard let gift = try? document.data(as: GiftItem.self) else { continue }
                document.reference.delete()
                Task { @MainActor in onGift(gift) }
            }
        }
        let feed = userRef(uid).collection("feed").addSnapshotListener { snapshot, _ in
            guard let snapshot else { return }
            for change in snapshot.documentChanges where change.type == .added {
                let document = change.document
                guard let item = try? document.data(as: FeedItem.self) else { continue }
                document.reference.delete()
                Task { @MainActor in onFeed(item) }
            }
        }
        // 好友名單：別人加你為好友時即時更新
        // 第一次從伺服器拿到的名單是「現有好友」，不算新加入
        let loadedFromServer = FlagBox()
        let friends = userRef(uid).collection("friends").addSnapshotListener { snapshot, _ in
            guard let snapshot else { return }
            let isInitialLoad = !loadedFromServer.value
            if !snapshot.metadata.isFromCache { loadedFromServer.value = true }
            let recent = Date.now.addingTimeInterval(-600)
            // 只挑出「對方剛剛加你」的：對方按的加入、不是這台寫的、而且是剛剛發生的
            let addedBy = isInitialLoad ? [] : snapshot.documentChanges
                .filter { $0.type == .added && !$0.document.metadata.hasPendingWrites }
                .compactMap { change -> String? in
                    guard let link = try? change.document.data(as: FriendLink.self),
                          link.addedBy == link.uid, link.addedAt > recent else { return nil }
                    return link.uid
                }
            Task { @MainActor in onFriendsChanged(addedBy) }
        }
        listeners = [inbox, feed, friends]
    }

    func stopListening() {
        listeners.forEach { $0.remove() }
        listeners = []
    }
}

/// 給 Firestore 監聽 closure 記狀態用
private final class FlagBox: @unchecked Sendable {
    var value = false
}
