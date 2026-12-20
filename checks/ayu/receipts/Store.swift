import Foundation

// The real ChatModsActionRead and ChatModsReadReceipts run against this isolated store.
struct PeerId: Hashable { let namespace: Int; let n: Int }
struct MessageId: Hashable { let peerId: PeerId; let namespace: Int; let id: Int32 }
struct MessageIndex { let id: MessageId }
struct Peer { let id: PeerId; let isForumOrMonoForum: Bool; var member = true; var access = true }
enum Namespaces {
    enum Peer { static let CloudUser = 0; static let SecretChat = 5 }
    enum Message { static let Cloud = 0; static let Local = 1 }
}
class SourceReferenceMessageAttribute {}
struct OutgoingMessageInfoAttribute {
    let chatModsReadId: Int32?
    let chatModsReadThread: Int64?
}
struct Message {
    let id: MessageId
    var index: MessageIndex { MessageIndex(id: self.id) }
    var attributes: [Any] = []
    var threadId: Int64? = nil
    var scheduleTime: Int32? = nil
}
struct MessageHistoryThreadData {
    var maxIncomingReadId: Int32 = 0
    var incomingUnreadCount: Int32 = 0
    var maxKnownMessageId: Int32 = 0
    var isMarkedUnread: Bool = true
    func get(_ ignored: Self.Type) -> Self? { self }
}
struct StoredMessageHistoryThreadInfo {
    let data: MessageHistoryThreadData
    init?(_ data: MessageHistoryThreadData) { self.data = data }
}
class Transaction {
    var retry: [MessageId] = []
    private var deferred: [() -> Void] = []
    func afterCommit(_ action: @escaping () -> Void) { deferred.append(action) }
    func commit() {
        let work = deferred
        deferred.removeAll()
        for action in work { action() }
    }
    func applyIncomingReadMaxId(_ id: MessageId) { reads.append(id) }
    var settings = ChatModsGhostSettings()
    var peers: [PeerId: Peer] = [:]
    var messages: [MessageId: Message] = [:]
    var reads: [MessageId] = []
    var topicReads: [Int64: Int32] = [:]
    var threads: [Int64: StoredMessageHistoryThreadInfo] = [:]
    func getPeer(_ id: PeerId) -> Peer? { peers[id] }
    func getMessage(_ id: MessageId) -> Message? { messages[id] }
    func getMessageHistoryThreadTopMessage(peerId: PeerId, threadId: Int64, namespaces: Set<Int>) -> MessageIndex? {
        messages.values.filter { $0.id.peerId == peerId && $0.threadId == threadId && namespaces.contains($0.id.namespace) }.max(by: { $0.id.id < $1.id.id })?.index
    }
    func getTopPeerMessageIndex(peerId: PeerId, namespace: Int) -> MessageIndex? {
        messages.values.filter { $0.id.peerId == peerId && $0.id.namespace == namespace }.max(by: { $0.id.id < $1.id.id })?.index
    }
    func getMessageHistoryThreadInfo(peerId: PeerId, threadId: Int64) -> StoredMessageHistoryThreadInfo? { threads[threadId] }
    func setMessageHistoryThreadInfo(peerId: PeerId, threadId: Int64, info: StoredMessageHistoryThreadInfo) { threads[threadId] = info }
    func getThreadMessageCount(peerId: PeerId, threadId: Int64, namespace: Int, fromIdExclusive: Int32, toIndex: MessageIndex) -> Int? {
        messages.values.filter { $0.id.peerId == peerId && $0.threadId == threadId && $0.id.namespace == namespace && $0.id.id > fromIdExclusive && $0.id.id <= toIndex.id.id }.count
    }
}
func addPendingThreadRead(transaction: Transaction, peerId: PeerId, threadId: Int64, maxId: Int32) {
    transaction.topicReads[threadId] = maxId
}
func _internal_applyMaxReadIndexInteractively(transaction: Transaction, stateManager: AccountStateManager, index: MessageIndex) {
    transaction.retry.append(index.id)
}
extension ChatModsGhostSettings {
    static func read(transaction: Transaction) -> Self { transaction.settings }
}
