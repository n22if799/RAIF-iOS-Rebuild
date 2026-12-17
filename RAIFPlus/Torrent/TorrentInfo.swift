import Foundation

struct TorrentFileEntry {
    let path: String
    let length: Int64
    let offset: Int64
}

/// The `info` dictionary of a torrent, plus the layout needed to stream one file.
struct TorrentInfo {
    let name: String
    let pieceLength: Int
    let pieceHashes: [Data]
    let files: [TorrentFileEntry]
    let totalLength: Int64

    var pieceCount: Int { pieceHashes.count }

    init?(infoData: Data) {
        guard let dict = Bencode.decode(infoData)?.dictValue else { return nil }
        guard let pieceLength = dict["piece length"]?.intValue, pieceLength > 0 else { return nil }
        guard let hashesBlob = dict["pieces"]?.dataValue else { return nil }

        let name = dict["name"]?.stringValue ?? "torrent"
        var hashes: [Data] = []
        var cursor = 0
        let bytes = [UInt8](hashesBlob)
        while cursor + 20 <= bytes.count {
            hashes.append(Data(bytes[cursor..<(cursor + 20)]))
            cursor += 20
        }
        guard !hashes.isEmpty else { return nil }

        var files: [TorrentFileEntry] = []
        var total: Int64 = 0
        if let list = dict["files"]?.listValue {
            for entry in list {
                guard let entryDict = entry.dictValue,
                      let length = entryDict["length"]?.intValue else { continue }
                let pathParts = entryDict["path"]?.listValue?.compactMap(\.stringValue) ?? [name]
                files.append(
                    TorrentFileEntry(
                        path: pathParts.joined(separator: "/"),
                        length: Int64(length),
                        offset: total
                    )
                )
                total += Int64(length)
            }
        } else if let length = dict["length"]?.intValue {
            files = [TorrentFileEntry(path: name, length: Int64(length), offset: 0)]
            total = Int64(length)
        }
        guard !files.isEmpty, total > 0 else { return nil }

        self.name = name
        self.pieceLength = pieceLength
        self.pieceHashes = hashes
        self.files = files
        self.totalLength = total

        // A corrupt torrent would otherwise read past its own end.
        let expected = Int((total + Int64(pieceLength) - 1) / Int64(pieceLength))
        if hashes.count < expected {
            return nil
        }
    }

    func pieceLength(at index: Int) -> Int {
        let start = Int64(index) * Int64(pieceLength)
        let remaining = totalLength - start
        return Int(max(0, min(Int64(pieceLength), remaining)))
    }

    /// Index of the file the add-on asked for, clamped to the real list.
    func file(at index: Int?) -> TorrentFileEntry {
        guard let index, files.indices.contains(index) else {
            return files.max { $0.length < $1.length } ?? files[0]
        }
        return files[index]
    }

    func pieceIndex(forByteInFile file: TorrentFileEntry, relative offset: Int64) -> Int {
        Int((file.offset + offset) / Int64(pieceLength))
    }
}

enum MagnetLink {
    /// `magnet:?xt=urn:btih:<hex>&tr=<tracker>` — base32 hashes are rejected.
    static func parse(_ raw: String) -> (infoHash: Data, trackers: [String], name: String?)? {
        guard raw.hasPrefix("magnet:?") else { return nil }
        let query = String(raw.dropFirst("magnet:?".count))
        var infoHash: Data?
        var trackers: [String] = []
        var name: String?

        for pair in query.components(separatedBy: "&") {
            let parts = pair.components(separatedBy: "=")
            guard parts.count == 2 else { continue }
            let key = parts[0]
            let value = parts[1].removingPercentEncoding ?? parts[1]

            switch key {
            case "xt":
                guard value.hasPrefix("urn:btih:") else { continue }
                let hash = String(value.dropFirst("urn:btih:".count))
                if hash.count == 40 {
                    infoHash = Data(hexString: hash)
                }
            case "tr":
                trackers.append(value)
            case "dn":
                name = value
            default:
                break
            }
        }

        guard let hash = infoHash, hash.count == 20 else { return nil }
        return (hash, trackers, name)
    }
}

extension Data {
    init?(hexString: String) {
        var bytes = [UInt8]()
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2, limitedBy: hexString.endIndex) ?? hexString.endIndex
            guard let byte = UInt8(hexString[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self = Data(bytes)
    }

    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}

struct PeerAddress: Hashable {
    let host: String
    let port: UInt16
}
