import Foundation

// Deterministic clock and small signal boundary for the production controller.
// Nothing here opens a connection. The test drives actual delegate events,
// transaction completions, retry/limit decisions and the outgoing API calls.
enum NoError: Error {}
struct RPCError: Error { let errorCode: Int32; let errorDescription: String? }
final class Tasks {
    var now: Double = 0
    var items: [(Double, () -> Void)] = []
    func after(_ delta: Double, _ run: @escaping () -> Void) { items.append((now + delta, run)) }
    func advance(_ delta: Double) {
        let until = now + delta
        var left = 5000
        while let i = items.indices.min(by: { items[$0].0 < items[$1].0 }), items[i].0 <= until {
            precondition(left > 0, "busy loop")
            left -= 1
            let (time, run) = items.remove(at:i)
            now = time
            run()
        }
        now = until
    }
}
let timer = Tasks()
enum Queue {
    static func mainQueue() -> Tasks { timer }
    static func concurrentDefaultQueue() -> Tasks { timer }
}
extension Tasks { func async(_ run: @escaping () -> Void) { after(0,run) } }
final class Token { var active = true }
final class MetaDisposable {
    private var token: Token?
    func set(_ new: Token?) { token?.active = false; token = new }
    func dispose() { set(nil) }
}
struct Signal<V,E:Error> {
    typealias Sink = (Result<V,E>) -> Void
    let run: (Token, @escaping Sink) -> Void
    static func single(_ v: V) -> Self { Self { _, sink in sink(.success(v)) } }
    func start(next: @escaping (V) -> Void, completed: (() -> Void)? = nil) -> Token {
        let token = Token()
        run(token) { if token.active, case let .success(value) = $0 { next(value) } }
        return token
    }
}
final class ValuePromise<T:Equatable> {
    private(set) var value: T
    private var subscribers: [(T) -> Void] = []
    init(_ value: T, ignoreRepeated: Bool = true) { self.value = value }
    func set(_ value: T) {
        if self.value == value { return }
        self.value = value
        subscribers.forEach { $0(value) }
    }
    func get() -> Signal<T, NoError> {
        Signal { token, sink in
            self.subscribers.append { if token.active { sink(.success($0)) } }
            sink(.success(self.value))
        }
    }
}
precedencegroup PipePriority { associativity: left higherThan: DefaultPrecedence }
infix operator |>: PipePriority
func |> <I,O>(arg: I, body: (I)->O) -> O { body(arg) }
func combineLatest<A,B>(_ a: Signal<A,NoError>, _ b: Signal<B,NoError>) -> Signal<(A,B),NoError> {
    Signal { token, sink in
        var first: A?, second: B?
        func emit() { if let first, let second { sink(.success((first,second))) } }
        a.run(token) { first = try? $0.get(); emit() }
        b.run(token) { second = try? $0.get(); emit() }
    }
}
func map<T,U,E>(_ body: @escaping (T) -> U) -> (Signal<T,E>) -> Signal<U,E> {
    { signal in Signal { token, sink in signal.run(token) { if token.active { sink($0.map(body)) } } } }
}
func mapToSignal<T,U,E>(_ body: @escaping (T) -> Signal<U,E>) -> (Signal<T,E>) -> Signal<U,E> {
    { signal in Signal { token, sink in
        signal.run(token) { value in
            guard token.active else { return }
            switch value {
            case let .success(x): body(x).run(token,sink)
            case let .failure(e): sink(.failure(e))
            }
        }
    } }
}
func `catch`<T,E,F>(_ body: @escaping (E) -> Signal<T,F>) -> (Signal<T,E>) -> Signal<T,F> {
    { signal in Signal { token,sink in
        signal.run(token) { result in
            guard token.active else { return }
            switch result {
            case let .success(x): sink(.success(x))
            case let .failure(e): body(e).run(token,sink)
            }
        }
    } }
}
func deliverOnMainQueue<T,E>(_ signal: Signal<T,E>) -> Signal<T,E> {
    Signal { token,sink in signal.run(token) { value in timer.async { if token.active { sink(value) } } } }
}
func delay<T,E>(_ seconds: Double, queue: Tasks) -> (Signal<T,E>) -> Signal<T,E> {
    { signal in Signal { token,sink in queue.after(seconds) { if token.active { signal.run(token,sink) } } } }
}
func timeout<T,E>(_ seconds: Double, queue: Tasks, alternate: Signal<T,E>) -> (Signal<T,E>) -> Signal<T,E> {
    { signal in Signal { token,sink in
        var done = false
        queue.after(seconds) {
            if token.active && !done { done = true; alternate.run(token,sink) }
        }
        signal.run(token) { if token.active && !done { done = true; sink($0) } }
    } }
}
final class Transaction {
    var settings = ChatModsGhostSettings()
    private var pending: [() -> Void] = []
    func afterCommit(_ action: @escaping () -> Void) { pending.append(action) }
    func commit() { let work = pending; pending.removeAll(); work.forEach { $0() } }
}
final class Postbox {
    let store = Transaction()
    let current = ValuePromise(ChatModsGhostSettings())
    func change(_ apply: (inout ChatModsGhostSettings) -> Void) {
        apply(&store.settings)
        current.set(store.settings)
    }
    func transaction<T>(_ block: @escaping (Transaction) -> T) -> Signal<T,NoError> {
        Signal { _,sink in sink(.success(block(self.store))); self.store.commit() }
    }
}
extension ChatModsGhostSettings {
    static func read(transaction: Transaction) -> Self { transaction.settings }
    static func observe(_ box: Postbox) -> Signal<Self,NoError> { box.current.get() }
}
enum Api {
    enum Bool { case boolTrue, boolFalse }
    struct Online { let expires: Int32 }
    enum Status { case userStatusOnline(Online), userStatusOffline(Int32), userStatusEmpty, userStatusRecently }
    struct UserData { let id: Int64; let status: Status? }
    enum User { case user(UserData), userEmpty }
    enum InputUser { case inputUserSelf }
    struct Change { let userId: Int64; let status: Status }
    enum Update { case updateUserStatus(Change), unrelated }
    struct SetOffline {}
    struct GetSelf {}
    enum functions {
        enum account {
            static func updateStatus(offline: Bool) -> SetOffline {
                guard case .boolTrue = offline else { fatalError("must never request online") }
                return SetOffline()
            }
        }
        enum users {
            static func getUsers(id: [InputUser]) -> GetSelf { precondition(id.count == 1); return GetSelf() }
        }
    }
}
struct UpdateGroup { let updates: [Api.Update] }
final class Network {
    var sends: [Double] = []
    var checks = 0
    var onSend: [(Result<Api.Bool,RPCError>) -> Void] = []
    var onCheck: [(Result<[Api.User],RPCError>) -> Void] = []
    func getApproximateRemoteTimestamp() -> Int32 { 1000 + Int32(timer.now) }
    func request(_ r: Api.SetOffline, automaticFloodWait: Bool) -> Signal<Api.Bool,RPCError> {
        precondition(!automaticFloodWait)
        return Signal { _,sink in
            self.sends.append(timer.now)
            self.onSend.append(sink)
        }
    }
    func request(_ r: Api.GetSelf, automaticFloodWait: Bool) -> Signal<[Api.User],RPCError> {
        precondition(!automaticFloodWait)
        return Signal { _,sink in self.checks += 1; self.onCheck.append(sink) }
    }
    func accept() { onSend.removeFirst()(.success(.boolTrue)); timer.advance(0.76) }
    func status(_ status: Api.Status?, user: Int64 = 17) {
        onCheck.removeFirst()(.success([.user(.init(id:user,status:status))]))
        timer.advance(0)
    }
}
