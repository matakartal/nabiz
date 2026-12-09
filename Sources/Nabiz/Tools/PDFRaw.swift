// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import CoreGraphics
import Foundation

/// Just enough of a PDF reader and writer to change what a page draws. PDFKit can show and annotate a page but
/// not take text out of it; this reads the file's own objects, rewrites a page's drawing instructions without the
/// chosen lines, and adds the result to the end of the file (an incremental update, as every PDF editor saves).
struct PDFRaw {
    enum Failure: Error, Equatable {
        case damaged(String)
        case encrypted
        case unsupported(String)
    }

    indirect enum Object: Equatable {
        case null
        case bool(Bool)
        case int(Int)
        case real(Double)
        case name(String)
        case string([UInt8])
        case array([Object])
        case dict(Dict)
        case ref(Int, Int)
        case stream(Dict, Int, Int)  // dictionary, where its bytes start in the file, how many

        var int: Int? {
            switch self {
            case .int(let value): value
            case .real(let value): Int(value)
            default: nil
            }
        }

        var number: Double? {
            switch self {
            case .int(let value): Double(value)
            case .real(let value): value
            default: nil
            }
        }

        var name: String? { if case .name(let value) = self { value } else { nil } }
        var dict: Dict? { if case .dict(let value) = self { value } else if case .stream(let value, _, _) = self { value } else { nil } }
        var array: [Object]? { if case .array(let value) = self { value } else { nil } }
    }

    /// A dictionary that keeps its keys' order, so a rewritten object reads like the old one.
    struct Dict: Equatable {
        var items: [(key: String, value: Object)] = []

        subscript(key: String) -> Object? {
            get { items.first { $0.key == key }?.value }
            set {
                if let index = items.firstIndex(where: { $0.key == key }) {
                    if let newValue { items[index].value = newValue } else { items.remove(at: index) }
                } else if let newValue {
                    items.append((key, newValue))
                }
            }
        }

        static func == (lhs: Dict, rhs: Dict) -> Bool {
            lhs.items.count == rhs.items.count && zip(lhs.items, rhs.items).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        }
    }

    private enum Entry {
        case free
        case direct(offset: Int)
        case compressed(stream: Int, index: Int)
    }

    /// An object stream's unpacked bytes, and where each object in it starts (by number, and in order).
    private struct ObjectStream {
        var data: [UInt8]
        var first: Int
        var offsets: [Int: Int] = [:]
        var order: [Int] = []
    }

    /// The object streams unpacked so far, shared by copies of the reader.
    private final class Unpacked: @unchecked Sendable {
        private let lock = NSLock()
        private var streams: [Int: ObjectStream] = [:]

        func get(_ number: Int) -> ObjectStream? { lock.withLock { streams[number] } }
        func set(_ number: Int, _ stream: ObjectStream) { lock.withLock { streams[number] = stream } }
    }

    let bytes: [UInt8]
    private let unpacked = Unpacked()
    private var entries: [Int: Entry] = [:]
    private(set) var trailer = Dict()
    /// The newest cross-reference section is a stream (PDF 1.5 and later), so the update writes one too.
    private var xrefIsStream = false
    private var lastXref = 0

    init(_ data: Data) throws {
        bytes = [UInt8](data)
        do {
            try readXref()
        } catch {
            try repair()
        }
        guard trailer["Root"] != nil else { throw Failure.damaged("no catalog") }
        if trailer["Encrypt"] != nil { throw Failure.encrypted }
    }

    // MARK: Cross-reference

    private mutating func readXref() throws {
        // `startxref` near the end says where the newest section is; each section points at the one before.
        let tail = max(0, bytes.count - 2048)
        guard let at = Self.lastIndex(of: Array("startxref".utf8), in: bytes, from: tail) else { throw Failure.damaged("no startxref") }
        var scanner = Scanner(bytes, at: at + 9)
        guard case .object(.int(let first)) = try scanner.token() else { throw Failure.damaged("startxref") }
        lastXref = first
        var next: Int? = first
        var seen = Set<Int>()
        var newest = true
        while let offset = next, offset >= 0, offset < bytes.count, seen.insert(offset).inserted {
            next = try readSection(at: offset, newest: newest)
            newest = false
        }
        guard !entries.isEmpty else { throw Failure.damaged("empty xref") }
    }

    /// Reads one section; earlier sections never override a later one. Returns the previous section's offset.
    private mutating func readSection(at offset: Int, newest: Bool) throws -> Int? {
        var scanner = Scanner(bytes, at: offset)
        scanner.skip()
        if scanner.starts(with: "xref") {
            scanner.position += 4
            while true {
                scanner.skip()
                if scanner.starts(with: "trailer") { scanner.position += 7; break }
                guard case .object(.int(let start)) = try scanner.token(),
                      case .object(.int(let count)) = try scanner.token(), count >= 0 else { throw Failure.damaged("xref table") }
                for number in start..<(start + count) {
                    guard case .object(.int(let place)) = try scanner.token(), case .object(.int) = try scanner.token(),
                          case .keyword(let kind) = try scanner.token() else { throw Failure.damaged("xref entry") }
                    if entries[number] == nil { entries[number] = kind == "n" ? .direct(offset: place) : .free }
                }
            }
            guard case .dict(let dict) = try scanner.object() else { throw Failure.damaged("trailer") }
            if newest { trailer = dict }
            // A file written for both old and new readers keeps some objects only in a stream next to the table.
            if let hybrid = dict["XRefStm"]?.int { _ = try? readSection(at: hybrid, newest: false) }
            return dict["Prev"]?.int
        }
        // A cross-reference stream.
        let object = try readIndirect(at: offset)
        guard case .stream(let dict, _, _) = object, dict["Type"]?.name == "XRef" else { throw Failure.damaged("xref stream") }
        let data = try decode(object)
        let widths = (dict["W"]?.array ?? []).compactMap(\.int)
        guard widths.count == 3 else { throw Failure.damaged("xref widths") }
        let size = dict["Size"]?.int ?? 0
        let index = (dict["Index"]?.array ?? [.int(0), .int(size)]).compactMap(\.int)
        let row = widths.reduce(0, +)
        var position = 0
        func field(_ width: Int, default value: Int) -> Int {
            guard width > 0 else { return value }
            var result = 0
            for _ in 0..<width {
                result = result << 8 | Int(position < data.count ? data[position] : 0)
                position += 1
            }
            return result
        }
        var pair = 0
        while pair + 1 < index.count {
            // A damaged count below zero reads as none (a range can't run backwards).
            for number in index[pair]..<(index[pair] + max(0, index[pair + 1])) {
                guard position + row <= data.count else { break }
                let type = field(widths[0], default: 1), second = field(widths[1], default: 0), third = field(widths[2], default: 0)
                guard entries[number] == nil else { continue }
                switch type {
                case 1: entries[number] = .direct(offset: second)
                case 2: entries[number] = .compressed(stream: second, index: third)
                default: entries[number] = .free
                }
            }
            pair += 2
        }
        if newest {
            trailer = dict
            xrefIsStream = true
        }
        return dict["Prev"]?.int
    }

    /// A file whose table is wrong: find every "12 0 obj" in it, and the last trailer (or the catalog).
    private mutating func repair() throws {
        entries = [:]
        xrefIsStream = false
        let obj = Array("obj".utf8)
        var index = 0
        while let found = Self.firstIndex(of: obj, in: bytes, from: index) {
            index = found + 3
            // Walk back over "<number> <generation> ".
            var start = found - 1
            func back(_ digits: Bool) -> Bool {
                let before = start
                while start >= 0, digits ? (bytes[start] >= 48 && bytes[start] <= 57) : Scanner.isSpace(bytes[start]) { start -= 1 }
                return start != before
            }
            guard back(false), back(true), back(false), back(true) else { continue }
            var scanner = Scanner(bytes, at: start + 1)
            if case .object(.int(let number)) = try? scanner.token() { entries[number] = .direct(offset: start + 1) }
        }
        if let at = Self.lastIndex(of: Array("trailer".utf8), in: bytes, from: 0) {
            var scanner = Scanner(bytes, at: at + 7)
            if case .dict(let dict) = try? scanner.object() { trailer = dict }
        }
        if trailer["Root"] == nil {
            for number in entries.keys.sorted() where (try? object(number))?.dict?["Type"]?.name == "Catalog" {
                trailer["Root"] = .ref(number, 0)
                break
            }
        }
        trailer["Prev"] = nil
        trailer["XRefStm"] = nil
        lastXref = -1
        guard !entries.isEmpty else { throw Failure.damaged("no objects") }
    }

    // MARK: Objects

    func object(_ number: Int) throws -> Object {
        switch entries[number] {
        case .direct(let offset): return try readIndirect(at: offset)
        case .compressed(let stream, let index):
            let unpacked = try objectStream(stream)
            guard let offset = unpacked.offsets[number] ?? (index < unpacked.order.count ? unpacked.order[index] : nil) else {
                throw Failure.damaged("object \(number)")
            }
            var scanner = Scanner(unpacked.data, at: unpacked.first + offset)
            return try scanner.object()
        case .free, nil: return .null
        }
    }

    /// A stream holding many small objects, unpacked once: a big file keeps hundreds of pages in one, and unpacking
    /// it again for each would take seconds.
    private func objectStream(_ number: Int) throws -> ObjectStream {
        if let known = unpacked.get(number) { return known }
        // Always a stream of its own in the file; one said to sit inside another is damage (and would never end).
        guard case .direct(let at) = entries[number] else { throw Failure.damaged("object stream") }
        let container = try readIndirect(at: at)
        guard let dict = container.dict, let count = dict["N"]?.int, let first = dict["First"]?.int else { throw Failure.damaged("object stream") }
        let data = try decode(container)
        var header = Scanner(data, at: 0)
        var found = ObjectStream(data: data, first: first)
        for _ in 0..<max(0, count) {
            guard case .object(.int(let objectNumber)) = try header.token(), case .object(.int(let offset)) = try header.token() else { break }
            if found.offsets[objectNumber] == nil { found.offsets[objectNumber] = offset }
            found.order.append(offset)
        }
        unpacked.set(number, found)
        return found
    }

    func resolve(_ object: Object?) throws -> Object {
        guard let object else { return .null }
        if case .ref(let number, _) = object { return try self.object(number) }
        return object
    }

    private func readIndirect(at offset: Int) throws -> Object {
        var scanner = Scanner(bytes, at: offset)
        guard case .object(.int) = try scanner.token(), case .object(.int) = try scanner.token(),
              case .keyword("obj") = try scanner.token() else { throw Failure.damaged("object at \(offset)") }
        let value = try scanner.object()
        guard case .dict(let dict) = value else { return value }
        scanner.skip()
        guard scanner.starts(with: "stream") else { return value }
        scanner.position += 6
        if scanner.position < bytes.count, bytes[scanner.position] == 13 { scanner.position += 1 }
        if scanner.position < bytes.count, bytes[scanner.position] == 10 { scanner.position += 1 }
        let start = scanner.position
        var length = (try? resolve(dict["Length"]))?.int ?? -1
        // A wrong length: the stream ends where "endstream" is.
        let end = Array("endstream".utf8)
        if length < 0 || start + length > bytes.count || !Self.near(end, in: bytes, at: start + length) {
            guard let found = Self.firstIndex(of: end, in: bytes, from: start) else { throw Failure.damaged("stream") }
            length = found - start
            while length > 0, Scanner.isSpace(bytes[start + length - 1]) { length -= 1 }
        }
        return .stream(dict, start, length)
    }

    /// A stream's bytes, unpacked. Only FlateDecode (with or without a PNG predictor), which is what pages and
    /// cross-reference streams use.
    func decode(_ object: Object) throws -> [UInt8] {
        guard case .stream(let dict, let start, let length) = object else { throw Failure.damaged("not a stream") }
        var data = Array(bytes[start..<(start + length)])
        let filters: [String]
        switch try resolve(dict["Filter"]) {
        case .name(let name): filters = [name]
        case .array(let list): filters = list.compactMap(\.name)
        default: filters = []
        }
        let parameters: Dict?
        switch try resolve(dict["DecodeParms"]) {
        case .dict(let value): parameters = value
        case .array(let list): parameters = list.first?.dict
        default: parameters = nil
        }
        for filter in filters {
            guard filter == "FlateDecode" || filter == "Fl" else { throw Failure.unsupported(filter) }
            data = try Self.inflate(data)
            if let predictor = parameters?["Predictor"]?.int, predictor >= 10 {
                data = Self.unpredict(data, columns: parameters?["Columns"]?.int ?? 1,
                                      colors: parameters?["Colors"]?.int ?? 1, bits: parameters?["BitsPerComponent"]?.int ?? 8)
            }
        }
        return data
    }

    /// Every page in order: its object number and generation.
    func pages() throws -> [(number: Int, generation: Int)] {
        let catalog = try resolve(trailer["Root"])
        guard case .ref(let rootNumber, let rootGeneration)? = catalog.dict?["Pages"] else { throw Failure.damaged("no page tree") }
        var result: [(Int, Int)] = []
        var seen = Set<Int>()
        func walk(_ number: Int, _ generation: Int) throws {
            guard seen.insert(number).inserted, let node = try object(number).dict else { return }
            if node["Type"]?.name == "Page" || (node["Kids"] == nil && node["Type"]?.name != "Pages") {
                result.append((number, generation))
                return
            }
            for kid in try resolve(node["Kids"]).array ?? [] {
                if case .ref(let kidNumber, let kidGeneration) = kid { try walk(kidNumber, kidGeneration) }
            }
        }
        try walk(rootNumber, rootGeneration)
        return result
    }

    /// What a page draws: all its content streams one after the other.
    func content(ofPage number: Int) throws -> [UInt8] {
        guard let page = try object(number).dict else { throw Failure.damaged("page") }
        var parts: [Object] = []
        switch page["Contents"] {
        case .array(let list)?: parts = list
        case .ref?:
            let resolved = try resolve(page["Contents"])
            if case .array(let list) = resolved { parts = list } else { parts = [page["Contents"]!] }
        default: return []
        }
        var result: [UInt8] = []
        for part in parts {
            result += try decode(resolve(part))
            result.append(10)
        }
        return result
    }

    // MARK: Writing

    /// The file with these pages drawing new content, added at its end.
    /// The first object number the file doesn't use yet.
    var nextNumber: Int { max(trailer["Size"]?.int ?? 0, (entries.keys.max() ?? 0) + 1) }

    /// The file with these pages drawing new content (and, when given, with new resources), plus new forms, added
    /// at its end. `next` is the first object number free after the forms.
    func replacingContents(_ contents: [Int: (content: [UInt8], resources: Dict?)], adding forms: [AddedForm] = [], next: Int? = nil) throws -> Data {
        let pageList = try pages()
        var output = bytes
        if output.last != 10 { output.append(10) }
        var size = next ?? nextNumber
        var written: [(number: Int, generation: Int, offset: Int)] = []
        for form in forms {
            written.append((form.number, 0, output.count))
            output += Array("\(form.number) 0 obj\n".utf8) + Self.serialize(.dict(form.dict)) + Array("\nstream\n".utf8)
            output += form.stream
            output += Array("\nendstream\nendobj\n".utf8)
        }
        for (index, change) in contents.sorted(by: { $0.key < $1.key }) where index < pageList.count {
            let content = change.content
            let page = pageList[index]
            guard var dict = try object(page.number).dict else { continue }
            let packed = Self.deflate(content)
            let number = size
            size += 1
            written.append((number, 0, output.count))
            output += Array("\(number) 0 obj\n<< /Length \(packed.count) /Filter /FlateDecode >>\nstream\n".utf8)
            output += packed
            output += Array("\nendstream\nendobj\n".utf8)
            dict["Contents"] = .ref(number, 0)
            if let resources = change.resources { dict["Resources"] = .dict(resources) }
            written.append((page.number, page.generation, output.count))
            output += Array("\(page.number) \(page.generation) obj\n".utf8)
            output += Self.serialize(.dict(dict))
            output += Array("\nendobj\n".utf8)
        }
        var tail = Dict()
        for key in ["Root", "Info", "ID"] { if let value = trailer[key] { tail[key] = value } }
        if lastXref >= 0 { tail["Prev"] = .int(lastXref) }
        if xrefIsStream {
            let number = size
            size += 1
            let offset = output.count
            written.append((number, 0, offset))
            var rows: [UInt8] = []
            var index: [Object] = []
            for entry in written.sorted(by: { $0.number < $1.number }) {
                index += [.int(entry.number), .int(1)]
                rows.append(1)
                rows += [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: entry.offset >> $0) }
                rows += [8, 0].map { UInt8(truncatingIfNeeded: entry.generation >> $0) }
            }
            var dict = tail
            dict["Type"] = .name("XRef")
            dict["Size"] = .int(size)
            dict["W"] = .array([.int(1), .int(4), .int(2)])
            dict["Index"] = .array(index)
            dict["Length"] = .int(rows.count)
            output += Array("\(number) 0 obj\n".utf8) + Self.serialize(.dict(dict)) + Array("\nstream\n".utf8)
            output += rows
            output += Array("\nendstream\nendobj\nstartxref\n\(offset)\n%%EOF\n".utf8)
        } else {
            let offset = output.count
            output += Array("xref\n".utf8)
            for entry in written.sorted(by: { $0.number < $1.number }) {
                output += Array(String(format: "%d 1\n%010d %05d n \n", entry.number, entry.offset, entry.generation).utf8)
            }
            var dict = tail
            dict["Size"] = .int(size)
            output += Array("trailer\n".utf8) + Self.serialize(.dict(dict)) + Array("\nstartxref\n\(offset)\n%%EOF\n".utf8)
        }
        return Data(output)
    }

    static func serialize(_ object: Object) -> [UInt8] {
        switch object {
        case .null: return Array("null".utf8)
        case .bool(let value): return Array((value ? "true" : "false").utf8)
        case .int(let value): return Array(String(value).utf8)
        case .real(let value): return Array(number(value).utf8)
        case .name(let value):
            var result: [UInt8] = [47]
            for byte in value.utf8 {
                if byte < 33 || byte > 126 || byte == 35 || Scanner.isDelimiter(byte) {
                    result += Array(String(format: "#%02X", byte).utf8)
                } else {
                    result.append(byte)
                }
            }
            return result
        case .string(let value): return [60] + Array(value.map { String(format: "%02X", $0) }.joined().utf8) + [62]
        case .array(let list): return [91] + list.map(serialize).joined(separator: [32]) + [93]
        case .dict(let dict), .stream(let dict, _, _):
            var result = Array("<<".utf8)
            for item in dict.items {
                result += serialize(.name(item.key)) + [32] + serialize(item.value) + [10]
            }
            return result + Array(">>".utf8)
        case .ref(let number, let generation): return Array("\(number) \(generation) R".utf8)
        }
    }

    static func number(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e9 { return String(Int(value)) }
        var text = String(format: "%.5f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    // MARK: Compression

    static func inflate(_ data: [UInt8]) throws -> [UInt8] {
        // PDF's Flate is zlib: two header bytes, then raw deflate (what Foundation's .zlib means).
        for skip in [2, 0] where data.count > skip {
            if let result = try? (Data(data[skip...]) as NSData).decompressed(using: .zlib) { return [UInt8](result as Data) }
        }
        throw Failure.damaged("flate")
    }

    static func deflate(_ data: [UInt8]) -> [UInt8] {
        guard let packed = try? (Data(data) as NSData).compressed(using: .zlib) else { return data }
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        let adler = b << 16 | a
        return [0x78, 0x9C] + [UInt8](packed as Data) + [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: adler >> $0) }
    }

    private static func unpredict(_ data: [UInt8], columns: Int, colors: Int, bits: Int) -> [UInt8] {
        let pixel = max(1, colors * bits / 8)
        let row = (columns * colors * bits + 7) / 8
        guard row > 0 else { return data }
        var result: [UInt8] = []
        var previous = [UInt8](repeating: 0, count: row)
        var index = 0
        while index + row < data.count + 1, index < data.count {
            let type = data[index]
            var line = Array(data[(index + 1)..<min(index + 1 + row, data.count)])
            if line.count < row { line += [UInt8](repeating: 0, count: row - line.count) }
            for i in 0..<row {
                let left = i >= pixel ? Int(line[i - pixel]) : 0
                let up = Int(previous[i])
                let corner = i >= pixel ? Int(previous[i - pixel]) : 0
                let value = Int(line[i])
                switch type {
                case 1: line[i] = UInt8(truncatingIfNeeded: value + left)
                case 2: line[i] = UInt8(truncatingIfNeeded: value + up)
                case 3: line[i] = UInt8(truncatingIfNeeded: value + (left + up) / 2)
                case 4:
                    let p = left + up - corner
                    let (pa, pb, pc) = (abs(p - left), abs(p - up), abs(p - corner))
                    line[i] = UInt8(truncatingIfNeeded: value + (pa <= pb && pa <= pc ? left : pb <= pc ? up : corner))
                default: break
                }
            }
            result += line
            previous = line
            index += row + 1
        }
        return result
    }

    // MARK: Searching bytes

    private static func near(_ needle: [UInt8], in bytes: [UInt8], at index: Int) -> Bool {
        var at = index
        while at < bytes.count, Scanner.isSpace(bytes[at]) { at += 1 }
        return at + needle.count <= bytes.count && Array(bytes[at..<(at + needle.count)]) == needle
    }

    static func firstIndex(of needle: [UInt8], in bytes: [UInt8], from start: Int) -> Int? {
        guard !needle.isEmpty, bytes.count >= needle.count, start <= bytes.count - needle.count else { return nil }
        var index = start
        while index <= bytes.count - needle.count {
            if bytes[index] == needle[0], Array(bytes[index..<(index + needle.count)]) == needle { return index }
            index += 1
        }
        return nil
    }

    static func lastIndex(of needle: [UInt8], in bytes: [UInt8], from start: Int) -> Int? {
        guard bytes.count >= needle.count else { return nil }
        var index = bytes.count - needle.count
        while index >= start {
            if bytes[index] == needle[0], Array(bytes[index..<(index + needle.count)]) == needle { return index }
            index -= 1
        }
        return nil
    }
}

// MARK: - Reading tokens

extension PDFRaw {
    struct Scanner {
        enum Token: Equatable {
            case object(Object)
            case keyword(String)
            case dictEnd
            case arrayEnd
            case end
        }

        let bytes: [UInt8]
        var position: Int

        init(_ bytes: [UInt8], at position: Int) {
            self.bytes = bytes
            // A damaged file can point before its own start: read as its end, where there is nothing to find.
            self.position = position < 0 ? bytes.count : position
        }

        static func isSpace(_ byte: UInt8) -> Bool { byte == 0 || byte == 9 || byte == 10 || byte == 12 || byte == 13 || byte == 32 }
        static func isDelimiter(_ byte: UInt8) -> Bool {
            byte == 40 || byte == 41 || byte == 60 || byte == 62 || byte == 91 || byte == 93 || byte == 123 || byte == 125 || byte == 47 || byte == 37
        }

        mutating func skip() {
            while position < bytes.count {
                if Self.isSpace(bytes[position]) {
                    position += 1
                } else if bytes[position] == 37 {
                    while position < bytes.count, bytes[position] != 10, bytes[position] != 13 { position += 1 }
                } else {
                    return
                }
            }
        }

        func starts(with word: String) -> Bool {
            let needle = Array(word.utf8)
            return position + needle.count <= bytes.count && Array(bytes[position..<(position + needle.count)]) == needle
        }

        private mutating func regular() -> [UInt8] {
            let start = position
            while position < bytes.count, !Self.isSpace(bytes[position]), !Self.isDelimiter(bytes[position]) { position += 1 }
            return Array(bytes[start..<position])
        }

        mutating func token() throws -> Token {
            skip()
            guard position < bytes.count else { return .end }
            let byte = bytes[position]
            switch byte {
            case 47:
                position += 1
                var name: [UInt8] = []
                let raw = regular()
                var index = 0
                while index < raw.count {
                    if raw[index] == 35, index + 2 < raw.count, let value = UInt8(String(decoding: raw[(index + 1)...(index + 2)], as: UTF8.self), radix: 16) {
                        name.append(value)
                        index += 3
                    } else {
                        name.append(raw[index])
                        index += 1
                    }
                }
                return .object(.name(String(decoding: name, as: UTF8.self)))
            case 40: return .object(.string(literal()))
            case 60:
                if position + 1 < bytes.count, bytes[position + 1] == 60 {
                    position += 2
                    return .keyword("<<")
                }
                return .object(.string(hex()))
            case 62:
                position += bytes.count > position + 1 && bytes[position + 1] == 62 ? 2 : 1
                return .dictEnd
            case 91:
                position += 1
                return .keyword("[")
            case 93:
                position += 1
                return .arrayEnd
            case 123, 125, 41:
                position += 1
                return .keyword(String(UnicodeScalar(byte)))
            default:
                let word = String(decoding: regular(), as: UTF8.self)
                if word.isEmpty {
                    position += 1
                    return .keyword("")
                }
                if let value = Int(word) { return .object(.int(value)) }
                if let first = word.first, first.isNumber || first == "-" || first == "+" || first == ".", let value = Double(word) {
                    return .object(.real(value))
                }
                switch word {
                case "true": return .object(.bool(true))
                case "false": return .object(.bool(false))
                case "null": return .object(.null)
                default: return .keyword(word)
                }
            }
        }

        private mutating func literal() -> [UInt8] {
            position += 1
            var result: [UInt8] = []
            var depth = 1
            while position < bytes.count {
                let byte = bytes[position]
                position += 1
                switch byte {
                case 40:
                    depth += 1
                    result.append(byte)
                case 41:
                    depth -= 1
                    if depth == 0 { return result }
                    result.append(byte)
                case 92:
                    guard position < bytes.count else { return result }
                    let next = bytes[position]
                    position += 1
                    switch next {
                    case 110: result.append(10)
                    case 114: result.append(13)
                    case 116: result.append(9)
                    case 98: result.append(8)
                    case 102: result.append(12)
                    case 13:
                        if position < bytes.count, bytes[position] == 10 { position += 1 }
                    case 10: break
                    case 48...55:
                        var value = Int(next - 48)
                        for _ in 0..<2 where position < bytes.count && (48...55).contains(bytes[position]) {
                            value = value * 8 + Int(bytes[position] - 48)
                            position += 1
                        }
                        result.append(UInt8(truncatingIfNeeded: value))
                    default: result.append(next)
                    }
                default: result.append(byte)
                }
            }
            return result
        }

        private mutating func hex() -> [UInt8] {
            position += 1
            var digits: [UInt8] = []
            while position < bytes.count, bytes[position] != 62 {
                let byte = bytes[position]
                if (48...57).contains(byte) || (65...70).contains(byte) || (97...102).contains(byte) { digits.append(byte) }
                position += 1
            }
            position += 1
            if digits.count % 2 == 1 { digits.append(48) }
            return stride(from: 0, to: digits.count, by: 2).compactMap {
                UInt8(String(decoding: digits[$0...($0 + 1)], as: UTF8.self), radix: 16)
            }
        }

        mutating func object() throws -> Object {
            try object(from: token())
        }

        mutating func object(from token: Token) throws -> Object {
            switch token {
            case .object(let value):
                // "12 0 R" is a reference.
                if case .int(let number) = value {
                    let saved = position
                    if case .object(.int(let generation))? = try? self.token(), case .keyword("R")? = try? self.token() {
                        return .ref(number, generation)
                    }
                    position = saved
                }
                return value
            case .keyword("<<"):
                var dict = Dict()
                while true {
                    let next = try self.token()
                    if next == .dictEnd || next == .end { break }
                    guard case .object(.name(let key)) = next else { continue }
                    let value = try object()
                    dict.items.append((key, value))
                }
                return .dict(dict)
            case .keyword("["):
                var list: [Object] = []
                while true {
                    let next = try self.token()
                    if next == .arrayEnd || next == .end { break }
                    list.append(try object(from: next))
                }
                return .array(list)
            case .keyword(let word):
                throw Failure.damaged("unexpected \(word)")
            default:
                throw Failure.damaged("unexpected token")
            }
        }
    }
}

// MARK: - Taking text out of a page

extension PDFRaw {
    /// A piece of text a page draws: where its first letter sits on the page (on the baseline), how tall the letters
    /// are there, and the font's description in the file.
    struct TextRun {
        var origin: CGPoint
        var size: CGFloat
        var font: Dict?
        /// Which way the letters run on the page (radians; 0 is left to right).
        var angle: CGFloat = 0
    }

    /// A form (a drawing kept apart and drawn by name) written again without some of its text.
    struct AddedForm {
        var number: Int
        var dict: Dict
        var stream: [UInt8]
    }

    /// What one pass over drawing instructions found, and what it takes out.
    fileprivate struct Walk {
        var cuts: [(range: Range<Int>, replacement: String)] = []
        var runs: [TextRun] = []
        var resources: Dict
        var resourcesChanged = false
        var removed = 0
    }

    /// The resources a page draws with, which may come from a page tree node above it.
    func resources(ofPage number: Int) -> Dict {
        var node = try? object(number).dict
        for _ in 0..<32 {
            guard let current = node else { break }
            if let found = (try? resolve(current["Resources"]))?.dict { return found }
            node = (try? resolve(current["Parent"]))?.dict
        }
        return Dict()
    }

    /// Every piece of text the page draws, its forms' too.
    func textRuns(ofPage index: Int) -> [TextRun] {
        guard let list = try? pages(), index < list.count, let content = try? content(ofPage: list[index].number) else { return [] }
        var added: [AddedForm] = []
        var next = nextNumber
        return walk(content, resources: resources(ofPage: list[index].number), ctm: .identity, rects: [], depth: 0, added: &added, next: &next).runs
    }

    /// Goes through drawing instructions and the forms they draw, noting each piece of text; the text starting inside
    /// `rects` (page coordinates) is taken out, forms holding some of it are copied without it into `added`.
    fileprivate func walk(_ content: [UInt8], resources: Dict, ctm start: CGAffineTransform, rects: [CGRect], depth: Int,
                          added: inout [AddedForm], next: inout Int) -> Walk {
        var result = Walk(resources: resources)
        var scanner = Scanner(content, at: 0)
        var operandStart: Int?
        var operands: [Object] = []
        var ctm = start
        var stack: [CGAffineTransform] = []
        var textMatrix = CGAffineTransform.identity
        var lineMatrix = CGAffineTransform.identity
        var leading = 0.0
        var fontName: String?
        var fontSize = 0.0
        var fonts: [String: Dict] = [:]

        func move(_ x: Double, _ y: Double) {
            lineMatrix = CGAffineTransform(translationX: x, y: y).concatenating(lineMatrix)
            textMatrix = lineMatrix
        }
        func font(_ name: String?) -> Dict? {
            guard let name else { return nil }
            if let known = fonts[name] { return known }
            let found = (try? resolve((try? resolve(result.resources["Font"]))?.dict?[name]))?.dict
            fonts[name] = found
            return found
        }
        /// Notes the text about to be drawn; true when it starts inside one of `rects`.
        func text() -> Bool {
            let matrix = textMatrix.concatenating(ctm)
            let point = CGPoint(x: matrix.tx, y: matrix.ty)
            let tall = CGSize(width: 0, height: fontSize).applying(matrix)
            let angle = atan2(matrix.b, matrix.a)
            result.runs.append(TextRun(origin: point, size: hypot(tall.width, tall.height), font: font(fontName), angle: abs(angle) < 0.001 ? 0 : angle))
            return rects.contains { point.y >= $0.minY - 2 && point.y <= $0.maxY + 1 && point.x >= $0.minX - 3 && point.x <= $0.maxX - 1 }
        }

        func finish() -> Walk {
            result.removed += result.cuts.count
            return result
        }

        while true {
            scanner.skip()
            let tokenStart = scanner.position
            guard let token = try? scanner.token() else { break }
            switch token {
            case .end:
                return finish()
            case .object, .keyword("<<"), .keyword("["):
                if operandStart == nil { operandStart = tokenStart }
                if let value = try? scanner.object(from: token) { operands.append(value) }
                continue
            case .keyword("BI"):
                // An inline picture: its bytes follow "ID" and end at "EI".
                while let next = try? scanner.token(), next != .end, next != .keyword("ID") {}
                scanner.position += 1
                while scanner.position + 2 <= content.count {
                    if content[scanner.position] == 69, content[scanner.position + 1] == 73,
                       scanner.position > 0, Scanner.isSpace(content[scanner.position - 1]),
                       scanner.position + 2 == content.count || Scanner.isSpace(content[scanner.position + 2]) || Scanner.isDelimiter(content[scanner.position + 2]) {
                        scanner.position += 2
                        break
                    }
                    scanner.position += 1
                }
            case .keyword(let op):
                let numbers = operands.compactMap(\.number)
                let range = (operandStart ?? tokenStart)..<scanner.position
                switch op {
                case "q": stack.append(ctm)
                case "Q": ctm = stack.popLast() ?? start
                case "cm" where numbers.count == 6:
                    ctm = CGAffineTransform(a: numbers[0], b: numbers[1], c: numbers[2], d: numbers[3], tx: numbers[4], ty: numbers[5]).concatenating(ctm)
                case "BT":
                    textMatrix = .identity
                    lineMatrix = .identity
                case "Tf" where operands.count == 2:
                    fontName = operands[0].name
                    fontSize = operands[1].number ?? fontSize
                case "Td" where numbers.count == 2: move(numbers[0], numbers[1])
                case "TD" where numbers.count == 2:
                    leading = -numbers[1]
                    move(numbers[0], numbers[1])
                case "Tm" where numbers.count == 6:
                    lineMatrix = CGAffineTransform(a: numbers[0], b: numbers[1], c: numbers[2], d: numbers[3], tx: numbers[4], ty: numbers[5])
                    textMatrix = lineMatrix
                case "TL" where numbers.count == 1: leading = numbers[0]
                case "T*": move(0, -leading)
                case "Tj", "TJ":
                    if text() { result.cuts.append((range, " ")) }
                case "'":
                    move(0, -leading)
                    if text() { result.cuts.append((range, " T* ")) }
                case "\"":
                    move(0, -leading)
                    if text(), numbers.count >= 2 {
                        result.cuts.append((range, " \(Self.number(numbers[0])) Tw \(Self.number(numbers[1])) Tc T* "))
                    }
                case "Do" where depth < 8:
                    guard let name = operands.first?.name, var forms = (try? resolve(result.resources["XObject"]))?.dict,
                          let form = try? resolve(forms[name]), case .stream(var dict, _, _) = form, dict["Subtype"]?.name == "Form",
                          let inside = try? decode(form) else { break }
                    let m = (dict["Matrix"]?.array ?? []).compactMap(\.number)
                    let matrix = m.count == 6 ? CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5]) : .identity
                    let own = (try? resolve(dict["Resources"]))?.dict ?? result.resources
                    let drawn = walk(inside, resources: own, ctm: matrix.concatenating(ctm), rects: rects, depth: depth + 1, added: &added, next: &next)
                    result.runs += drawn.runs
                    guard drawn.removed > 0 else { break }
                    let packed = Self.deflate(Self.apply(drawn.cuts, to: inside))
                    dict["DecodeParms"] = nil
                    dict["Filter"] = .name("FlateDecode")
                    dict["Length"] = .int(packed.count)
                    if drawn.resourcesChanged { dict["Resources"] = .dict(drawn.resources) }
                    added.append(AddedForm(number: next, dict: dict, stream: packed))
                    forms[name] = .ref(next, 0)
                    next += 1
                    result.resources["XObject"] = .dict(forms)
                    result.resourcesChanged = true
                    result.removed += drawn.removed
                default: break
                }
            default:
                break
            }
            operandStart = nil
            operands = []
        }
        return finish()
    }

    fileprivate static func apply(_ cuts: [(range: Range<Int>, replacement: String)], to content: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        var at = 0
        for cut in cuts.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) where cut.range.lowerBound >= at {
            result += content[at..<cut.range.lowerBound]
            result += Array(cut.replacement.utf8)
            at = cut.range.upperBound
        }
        result += content[at...]
        return result
    }
}

extension PDFTools {
    /// Takes the text drawn at `lines` (page index → rectangles in page coordinates) out of the pages themselves,
    /// forms they draw included, so it can't be found, copied or read any more. Returns the new file and how many
    /// pieces were taken out.
    static func removeText(_ data: Data, lines: [Int: [CGRect]]) throws -> (data: Data, removed: Int) {
        let raw = try PDFRaw(data)
        let pages = try raw.pages()
        var changes: [Int: (content: [UInt8], resources: PDFRaw.Dict?)] = [:]
        var added: [PDFRaw.AddedForm] = []
        var next = raw.nextNumber
        var removed = 0
        for (index, rects) in lines where index < pages.count && !rects.isEmpty {
            let number = pages[index].number
            let content = try raw.content(ofPage: number)
            let result = raw.walk(content, resources: raw.resources(ofPage: number), ctm: .identity, rects: rects, depth: 0, added: &added, next: &next)
            guard result.removed > 0 else { continue }
            changes[index] = (PDFRaw.apply(result.cuts, to: content), result.resourcesChanged ? result.resources : nil)
            removed += result.removed
        }
        guard !changes.isEmpty else { return (data, 0) }
        return (try raw.replacingContents(changes, adding: added, next: next), removed)
    }
}
