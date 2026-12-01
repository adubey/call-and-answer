import Foundation

/// One note of a song. `degree` is a scale degree of the C major octave on the toy xylophone:
/// 1=C(low, violet) 2=D 3=E 4=F 5=G 6=A 7=B 8=C(high, crimson).
struct Note: Hashable {
    let degree: Int
    /// Length in quarter notes.
    let beats: Double
    /// The lyric syllable sung on this note, if the song has words.
    let syllable: String?
    /// True if the next note's syllable belongs to the same word (Twin- kle).
    let wordContinues: Bool
}

/// A song and where it may be split into phrases. The app plays one group of notes,
/// the child plays it back, then the next group. Songs are read from data/songs.txt.
struct Song: Identifiable, Hashable {
    /// How strong the break after a note is. Higher levels are split first.
    enum Break: Int { case none = 0, weak = 1, phrase = 2, line = 3 }

    let id: String
    let title: String
    let status: String
    let notes: [Note]
    /// `breaks[i]` is the break between notes[i] and notes[i + 1].
    let breaks: [Break]

    var degrees: [Int] { notes.map(\.degree) }

    /// The song split into groups of at most `maxNotes` notes. A group longer than that is
    /// split at its strongest breaks, then again if a part is still too long. A group with
    /// no breaks inside it is kept whole, even if it is longer than `maxNotes`.
    func chunkRanges(maxNotes m: Int) -> [Range<Int>] {
        func split(_ r: Range<Int>) -> [Range<Int>] {
            guard r.count > m else { return [r] }
            let gaps = r.lowerBound..<(r.upperBound - 1)
            let strongest = gaps.map { breaks[$0].rawValue }.max() ?? 0
            guard strongest > 0 else { return [r] }
            var parts: [Range<Int>] = [], start = r.lowerBound
            for g in gaps where breaks[g].rawValue == strongest {
                parts.append(start..<(g + 1)); start = g + 1
            }
            parts.append(start..<r.upperBound)
            return parts.flatMap(split)
        }
        return notes.isEmpty ? [] : split(0..<notes.count)
    }

    func chunked(maxNotes m: Int) -> [[Int]] {
        chunkRanges(maxNotes: m).map { Array(degrees[$0]) }
    }
}

enum SongFile {
    struct ParseError: Error, CustomStringConvertible {
        let line: Int, message: String
        var description: String { "songs.txt line \(line): \(message)" }
    }

    static let noteNames = ["C": 1, "D": 2, "E": 3, "F": 4, "G": 5, "A": 6, "B": 7, "C'": 8]

    /// Parses the song file format described at the top of data/songs.txt.
    static func parse(_ text: String) throws -> [Song] {
        var songs: [Song] = []
        var header: (id: String, title: String, status: String)?
        var notes: [Note] = [], breaks: [Song.Break] = []
        var pending: Song.Break = .none    // strongest break written since the last note

        func finish() {
            guard let h = header else { return }
            songs.append(Song(id: h.id, title: h.title, status: h.status, notes: notes, breaks: breaks))
            notes = []; breaks = []; pending = .none
        }

        for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
            let n = i + 1
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("song ") {
                finish()
                let f = line.dropFirst(5).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                guard f.count == 3, ["reviewed", "draft", "copy"].contains(f[2]) else {
                    throw ParseError(line: n, message: "expected: song <id> | <title> | reviewed/draft/copy")
                }
                header = (f[0], f[1], f[2])
                continue
            }
            guard header != nil else { throw ParseError(line: n, message: "notes before any song line") }
            if !notes.isEmpty { pending = .line }    // a new line of the song
            for token in line.split(separator: " ", omittingEmptySubsequences: true).map(String.init) {
                switch token {
                case "/": pending = max(pending, .weak); continue
                case "|": pending = max(pending, .phrase); continue
                case "||": pending = .line; continue
                default: break
                }
                let parts = token.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                var syllable: String?, name: String, beats = 1.0
                switch parts.count {
                case 1: name = parts[0]
                case 2 where Double(parts[1]) != nil: name = parts[0]; beats = Double(parts[1])!
                case 2: syllable = parts[0]; name = parts[1]
                case 3: syllable = parts[0]; name = parts[1]
                    guard let b = Double(parts[2]) else { throw ParseError(line: n, message: "bad beats in \(token)") }
                    beats = b
                default: throw ParseError(line: n, message: "bad note \(token)")
                }
                guard let degree = noteNames[name], beats > 0 else {
                    throw ParseError(line: n, message: "bad note \(token)")
                }
                var continues = false
                if var s = syllable, s.hasSuffix("-") { s.removeLast(); syllable = s; continues = true }
                if !notes.isEmpty { breaks.append(pending) }
                pending = .none
                notes.append(Note(degree: degree, beats: beats, syllable: syllable, wordContinues: continues))
            }
        }
        finish()
        return songs
    }

    /// data/songs.txt: copied into the app by build.sh, or read from the source tree.
    static func load() -> [Song] {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("data/songs.txt")
        let url = Bundle.main.url(forResource: "songs", withExtension: "txt") ?? source
        do { return try parse(String(contentsOf: url, encoding: .utf8)) }
        catch { fatalError("Could not load songs from \(url.path): \(error)") }
    }
}

extension Song.Break: Comparable {
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

enum Songs {
    static let freePlayID = "freeplay"
    static let freePlay = Song(id: freePlayID, title: "Free Play", status: "copy", notes: [], breaks: [])
    static var all: [Song] { [freePlay] + playable }
    static let playable: [Song] = SongFile.load()
}
