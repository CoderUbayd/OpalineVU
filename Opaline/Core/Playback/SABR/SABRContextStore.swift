import Foundation

/// The SABR contexts the server hands out mid-stream and expects to hear back.
///
/// `SABR_CONTEXT_UPDATE` (part 57) carries a typed blob that the client is
/// meant to return in `streamerContext.sabrContexts` (field 5) of every later
/// request. Types the server asked to hold back are named in
/// `unsentSabrContexts` (field 6) instead. `SABR_CONTEXT_SENDING_POLICY`
/// (part 59) starts, stops or discards types. Field numbers follow LuanRT's
/// googlevideo protos. These parts used to be dropped, so the server never got
/// its own contexts back.
final class SABRContextStore {
    private struct Entry {
        let value: Data
        var sends: Bool
    }

    private let lock = NSLock()
    private var entries: [Int: Entry] = [:]

    /// The `sabrContexts` and `unsentSabrContexts` fields, ready to append to
    /// a `streamerContext`. Empty until the server has sent an update.
    var streamerFields: Data {
        lock.lock()
        defer { lock.unlock() }
        var fields = Data()
        for (type, entry) in entries.sorted(by: { $0.key < $1.key }) {
            if entry.sends {
                var context = Protobuf.int(1, type)
                context += Protobuf.bytes(2, entry.value)
                fields += Protobuf.bytes(5, context)
            } else {
                fields += Protobuf.int(6, type)
            }
        }
        return fields
    }

    /// A repeated int field, whether sent one value at a time or packed.
    private static func types(_ values: [Protobuf.Value]?) -> [Int] {
        var result: [Int] = []
        for value in values ?? [] {
            switch value {
            case .number(let number):
                result.append(number)
            case .data(let packed):
                var offset = 0
                while let (number, next) = Protobuf.readVarint(packed, offset) {
                    result.append(Int(number))
                    offset = next
                }
            }
        }
        return result
    }

    /// `SabrContextUpdate`: type 1, value 3, sendByDefault 4, writePolicy 5
    /// (2 = keep what is already held).
    func apply(update payload: Data) {
        let fields = Protobuf.parse(payload)
        guard let type = fields.number(1), let value = fields.data(3) else {
            return
        }
        lock.lock()
        defer { lock.unlock() }
        let held = entries[type]
        if held != nil, fields.number(5) == 2 {
            return
        }
        if held?.value != value {
            AppLog.hls("sabr context update type=\(type) \(value.count)B")
        }
        entries[type] = Entry(value: value, sends: fields.number(4) == 1)
    }

    /// `SabrContextSendingPolicy`: start 1, stop 2, discard 3, each a
    /// repeated type that may arrive packed.
    func apply(policy payload: Data) {
        let fields = Protobuf.parse(payload)
        lock.lock()
        defer { lock.unlock() }
        for type in Self.types(fields[1]) {
            entries[type]?.sends = true
        }
        for type in Self.types(fields[2]) {
            entries[type]?.sends = false
        }
        for type in Self.types(fields[3]) {
            entries[type] = nil
        }
    }
}
