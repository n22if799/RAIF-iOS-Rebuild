import Foundation

/// Minimal bencode for torrent metadata, tracker responses and extension messages.
enum Bencode {
    indirect enum Value {
        case int(Int)
        case bytes(Data)
        case list([Value])
        case dict([String: Value])

        var intValue: Int? { if case .int(let v) = self { return v }; return nil }
        var dataValue: Data? { if case .bytes(let v) = self { return v }; return nil }
        var stringValue: String? { dataValue.flatMap { String(data: $0, encoding: .utf8) } }
        var listValue: [Value]? { if case .list(let v) = self { return v }; return nil }
        var dictValue: [String: Value]? { if case .dict(let v) = self { return v }; return nil }
    }

    // MARK: Encode

    static func encode(_ value: Value) -> Data {
        var out = Data()
        write(value, into: &out)
        return out
    }

    private static func write(_ value: Value, into out: inout Data) {
        switch value {
        case .int(let number):
            out.append(contentsOf: Array("i\(number)e".utf8))
        case .bytes(let data):
            out.append(contentsOf: Array("\(data.count):".utf8))
            out.append(data)
        case .list(let items):
            out.append(UInt8(ascii: "l"))
            for item in items { write(item, into: &out) }
            out.append(UInt8(ascii: "e"))
        case .dict(let dict):
            out.append(UInt8(ascii: "d"))
            for key in dict.keys.sorted() {
                let keyData = Data(key.utf8)
                out.append(contentsOf: Array("\(keyData.count):".utf8))
                out.append(keyData)
                write(dict[key]!, into: &out)
            }
            out.append(UInt8(ascii: "e"))
        }
    }

    // MARK: Decode

    static func decode(_ data: Data) -> Value? {
        let bytes = [UInt8](data)
        var index = 0
        return parse(bytes, &index)
    }

    static func decode(_ data: Data, from start: Int, length: Int) -> Value? {
        guard start >= 0, length > 0, start + length <= data.count else { return nil }
        let slice = data.subdata(in: start..<(start + length))
        return decode(slice)
    }

    private static func parse(_ bytes: [UInt8], _ index: inout Int) -> Value? {
        guard index < bytes.count else { return nil }
        switch bytes[index] {
        case UInt8(ascii: "i"):
            index += 1
            var digits = ""
            while index < bytes.count, bytes[index] != UInt8(ascii: "e") {
                digits.append(Character(UnicodeScalar(bytes[index])))
                index += 1
            }
            index += 1
            return Int(digits).map(Value.int)
        case UInt8(ascii: "l"):
            index += 1
            var items: [Value] = []
            while index < bytes.count, bytes[index] != UInt8(ascii: "e") {
                guard let item = parse(bytes, &index) else { return nil }
                items.append(item)
            }
            index += 1
            return .list(items)
        case UInt8(ascii: "d"):
            index += 1
            var dict: [String: Value] = [:]
            while index < bytes.count, bytes[index] != UInt8(ascii: "e") {
                guard let key = parse(bytes, &index)?.stringValue,
                      let value = parse(bytes, &index) else { return nil }
                dict[key] = value
            }
            index += 1
            return .dict(dict)
        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            var digits = ""
            while index < bytes.count, bytes[index] != UInt8(ascii: ":") {
                digits.append(Character(UnicodeScalar(bytes[index])))
                index += 1
            }
            index += 1
            guard let length = Int(digits), index + length <= bytes.count else { return nil }
            let slice = Data(bytes[index..<(index + length)])
            index += length
            return .bytes(slice)
        default:
            return nil
        }
    }
}
