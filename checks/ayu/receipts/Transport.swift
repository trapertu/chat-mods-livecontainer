// Deterministic test doubles for the wire request and signal boundary.
// The actual capture, account guards, RPC selection, response mapping,
// duplicate suppression and post-commit callbacks come from the app.
import Foundation

enum NoError: Error {}
enum RPCError: Error { case rejected }
final class ValuePromise<T: Equatable> {
    var value: T
    init(_ value: T, ignoreRepeated: Bool) { self.value = value }
    func set(_ value: T) { self.value = value }
}
struct Queue {
    static func mainQueue() -> Queue { Queue() }
    static func concurrentDefaultQueue() -> Queue { Queue() }
    func async(_ action: () -> Void) { action() }
}
precedencegroup PipePriority {
    associativity: left
    higherThan: DefaultPrecedence
}
infix operator |>: PipePriority
func |> <I,O>(arg: I, body: (I)->O) -> O { body(arg) }
struct Signal<V,E: Error> {
    typealias Callback = (Result<V,E>) -> Void
    let subscribe: (@escaping Callback) -> Void
    static func single(_ value: V) -> Self { Self { $0(.success(value)) } }
    func startStandalone(next: ((V) -> Void)? = nil) -> Int {
        subscribe { if case let .success(v) = $0 { next?(v) } }
        return 0
    }
}
func map<T,U,E>(_ body: @escaping (T) -> U) -> (Signal<T,E>) -> Signal<U,E> {
    { signal in Signal { sink in signal.subscribe { sink($0.map(body)) } } }
}
func `catch`<T,E,F>(_ body: @escaping (E) -> Signal<T,F>) -> (Signal<T,E>) -> Signal<T,F> {
    { signal in Signal { sink in
        signal.subscribe { result in
            switch result {
            case let .success(value): sink(.success(value))
            case let .failure(error): body(error).subscribe(sink)
            }
        }
    } }
}
func timeout<T,E>(_ seconds: Double, queue: Queue, alternate: Signal<T,E>) -> (Signal<T,E>) -> Signal<T,E> {
    { $0 }
}
func deliverOnMainQueue<T,E>(_ signal: Signal<T,E>) -> Signal<T,E> { signal }
func ignoreValues<T>(_ signal: Signal<T,NoError>) -> Signal<Never,NoError> { Signal { _ in signal.subscribe { _ in } } }
struct Postbox {
    let store: Transaction
    func transaction<T>(_ block: @escaping (Transaction) -> T) -> Signal<T, NoError> {
        Signal { sink in
            let value = block(store)
            store.commit()
            sink(.success(value))
        }
    }
}

struct Request<T> {
    let method: String
    let peer: PeerId
    let maxId: Int32
    let response: T
}
enum Api {
    enum Bool { case boolTrue, boolFalse }
    struct Channel { let channelId: Int; let accessHash: Int }
    enum InputChannel { case inputChannel(Channel) }
    enum InputPeer { case inputPeerChannel(Channel), inputPeerUser(PeerId) }
    struct Affected { let pts: Int32; let ptsCount: Int32 }
    enum AffectedMessages { case affectedMessages(Affected) }
    enum functions {
        enum messages {
            static func readHistory(peer: InputPeer, maxId: Int32) -> Request<AffectedMessages> {
                guard case let .inputPeerUser(id) = peer else { fatalError("channel routed to the user method") }
                return Request(method: "messages.readHistory", peer: id, maxId: maxId, response: .affectedMessages(.init(pts: 123, ptsCount: 1)))
            }
        }
        enum channels {
            static func readHistory(channel: InputChannel, maxId: Int32) -> Request<Bool> {
                switch channel {
                case let .inputChannel(data):
                    precondition(data.accessHash == 777)
                    return Request(method: "channels.readHistory", peer: PeerId(namespace: 2, n: data.channelId), maxId: maxId, response: .boolTrue)
                }
            }
        }
    }
}
func peerKeepsReadState(_ peer: Peer?) -> Bool { peer?.member == true }
func apiInputPeer(_ peer: Peer) -> Api.InputPeer? {
    guard peer.access else { return nil }
    if peer.id.namespace == 2 { return .inputPeerChannel(.init(channelId: peer.id.n, accessHash: 777)) }
    return .inputPeerUser(peer.id)
}
final class Network {
    var requests: [(String, PeerId, Int32)] = []
    var callbacks: [(Bool) -> Void] = []
    func request<T>(_ request: Request<T>, automaticFloodWait: Bool) -> Signal<T,RPCError> {
        precondition(request.maxId > 0 && !automaticFloodWait)
        return Signal { sink in
            self.requests.append((request.method, request.peer, request.maxId))
            self.callbacks.append { success in
                if success { sink(.success(request.response)) } else { sink(.failure(.rejected)) }
            }
        }
    }
    func reply(_ accept: Bool, at index: Int = 0) { callbacks.remove(at: index)(accept) }
}
enum UpdateGroup { case updatePts(pts: Int32, ptsCount: Int32) }
final class AccountStateManager {
    let accountPeerId = PeerId(namespace: 0, n: 1)
    let postbox: Postbox
    let network = Network()
    let chatModsReadReceipts = ChatModsReadReceipts()
    var updates = 0
    init(_ transaction: Transaction) { self.postbox = Postbox(store: transaction) }
    func chatModsDidInteract(transaction: Transaction) {}
    var confirmedReads = 0
    func chatModsDidConfirmRead(transaction: Transaction) {
        transaction.afterCommit { self.confirmedReads += 1 }
    }
    func addUpdateGroups(_ groups: [UpdateGroup]) {
        for case let .updatePts(pts, count) in groups {
            precondition(pts == 123 && count == 1)
            updates += 1
        }
    }
}
