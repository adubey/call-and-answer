import Foundation

/// Headless check of the trainer's logic. Run: CallAndAnswer --selftest
@MainActor
final class MockIO: TrainerIO {
    var played: [Int] = []
    var errors = 0
    var rows: [Int] = []
    func showPad(row: Int, degree: Int, lit: Bool) {}
    func showAllPads(lit: Bool) {}
    func playNote(_ degree: Int, row: Int) { played.append(degree); rows.append(row) }
    func playError() { errors += 1 }
}

@MainActor
enum SelfTest {
    static func run() async -> Bool {
        var failures = 0
        // A song is split well if the groups cover the tune in order, and each group has at most
        // m notes or has no break inside it (it is never split).
        func splitsWell(_ song: Song, _ m: Int) -> Bool {
            let r = song.chunkRanges(maxNotes: m)
            return r.first?.lowerBound == 0 && r.last?.upperBound == song.notes.count
                && zip(r, r.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound }
                && r.allSatisfy { $0.count <= m || $0.dropLast().allSatisfy { song.breaks[$0] == .none } }
        }
        func check(_ ok: Bool, _ what: String) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { failures += 1 }
        }
        func waitFor(_ trainer: Trainer, _ mode: Trainer.Mode) async -> Bool {
            for _ in 0..<400 {
                if trainer.mode == mode { return true }
                try? await Task.sleep(for: .milliseconds(5))
            }
            return false
        }

        // 1. Every song plays through when the child answers correctly.
        for song in Songs.playable {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            t.start(song)
            let chunks = song.chunked(maxNotes: t.maxNotes)
            check(splitsWell(song, 2), "\(song.title): split at its breaks into chunks of at most 2")
            for phrase in chunks {
                let ok = await waitFor(t, .listening)
                check(ok, "\(song.title): listening before phrase \(phrase)")
                if !ok { break }
                for n in phrase { t.handlePress(n) }
                _ = await waitFor(t, .celebrating)
            }
            let done = await waitFor(t, .idle)
            check(done && io.errors == 0, "\(song.title): finished with \(io.errors) errors")
            check(!song.notes.isEmpty && song.breaks.count == song.notes.count - 1
                  && song.degrees.allSatisfy { (1...8).contains($0) },
                  "\(song.title): notes within 1...8, one break between each pair")
            for m in 3...4 {
                check(splitsWell(song, m), "\(song.title): chunks of at most \(m)")
            }
        }

        // 2. Too many wrong presses -> error sound and the phrase is replayed.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            let song = Songs.all.first { $0.id == "twinkle" }!
            t.start(song)
            _ = await waitFor(t, .listening)
            for _ in 0..<3 { t.handlePress(8) }        // first phrase is [1,1,5,5]; 8 is wrong
            check(t.mode == .demo, "3 wrong presses -> app takes over to replay")
            _ = await waitFor(t, .listening)
            check(io.errors == 1, "error sound played once")
            check(t.phraseIndex == 0, "replays the same phrase")
            for n in [1, 1, 5, 5] { t.handlePress(n) }
            _ = await waitFor(t, .celebrating)
            check(t.mode == .celebrating, "then accepts the right answer")
        }

        // 3. Fewer wrong presses than the limit are forgiven.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            t.start(Songs.all.first { $0.id == "twinkle" }!)
            _ = await waitFor(t, .listening)
            for n in [8, 1, 3, 1, 5, 5] { t.handlePress(n) }
            check(t.mode == .celebrating && io.errors == 0, "2 mistakes are forgiven")
        }

        // 4. Presses during the demo are ignored; free play works when idle.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            t.handlePress(4)
            check(io.played == [4], "free play when idle")
            t.start(Songs.playable[1])
            let before = io.played.count
            t.handlePress(2)
            check(io.played.count == before, "ignored during demo")
        }

        // 5. Breaks: the song file format, and the reviewed Twinkle breaks.
        do {
            let parsed = try? SongFile.parse("""
                # comment
                song t | Test | draft
                Twin-:C kle:C:2 / G | A
                C' B:0.5
                """)
            let t = parsed?.first
            check(parsed?.count == 1 && t?.degrees == [1, 1, 5, 6, 8, 7]
                  && t?.breaks == [.none, .weak, .phrase, .line, .none]
                  && t?.notes.map(\.beats) == [1, 2, 1, 1, 1, 0.5]
                  && t?.notes[0].syllable == "Twin" && t?.notes[0].wordContinues == true
                  && t?.notes[2].syllable == nil,
                  "song file: notes, beats, syllables and break levels")
            check((try? SongFile.parse("song x | X | draft\nC H")) == nil, "song file: bad note rejected")

            let twinkle = Songs.playable.first { $0.id == "twinkle-full" }!
            let verse: [[Int]] = [[1, 1, 5, 5], [6, 6, 5], [4, 4, 3, 3], [2, 2, 1]]
            let middle: [[Int]] = [[5, 5, 4, 4], [3, 3, 2], [5, 5, 4, 4], [3, 3, 2]]
            for m in 2...4 {
                let c = twinkle.chunked(maxNotes: m)
                check(c == verse + middle + verse, "Twinkle at \(m) notes keeps \"twinkle twinkle\" together: \(c)")
            }
            let hot = Songs.playable.first { $0.id == "hotcross" }!
            check(hot.chunked(maxNotes: 3) == [[3, 2, 1], [3, 2, 1], [1, 1, 1, 1], [2, 2, 2, 2], [3, 2, 1]],
                  "Hot Cross Buns at 3 notes")
            check(hot.chunked(maxNotes: 8) == [[3, 2, 1, 3, 2, 1], [1, 1, 1, 1, 2, 2, 2, 2], [3, 2, 1]],
                  "Hot Cross Buns at 8 notes splits only at line ends")
        }

        // 6. Free play: any pad sounds and blinks; no song is running.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            t.start(Songs.playable[0])
            t.startFreePlay()
            check(t.isFreePlay && t.mode == .idle && t.song == nil, "free play stops any song")
            t.handlePress(2); t.handlePress(7)
            check(io.played == [2, 7], "free play plays pressed notes")
        }

        // 7. Bottom-row (piano) pads: playable in free play, and count as the same note in a song.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            t.startFreePlay()
            t.handlePress(3, row: 1)
            check(io.played == [3] && io.rows == [1], "free play: bottom row plays")
            t.start(Songs.playable.first { $0.id == "twinkle" }!)
            _ = await waitFor(t, .listening)
            t.handlePress(1, row: 1); t.handlePress(1, row: 0)     // first phrase is [1, 1, 5, 5]
            t.handlePress(5, row: 1); t.handlePress(5, row: 0)
            check(t.mode == .celebrating, "song: either row answers correctly")
        }

        // 8. Cancelling right after Start must not leave the pads dark in free play.
        do {
            final class Spy: TrainerIO {
                var lit: Set<PadKey> = PadKey.all
                func showPad(row: Int, degree: Int, lit on: Bool) {
                    let k = PadKey(row: row, degree: degree)
                    if on { lit.insert(k) } else { lit.remove(k) }
                }
                func showAllPads(lit on: Bool) { lit = on ? PadKey.all : [] }
                func playNote(_ degree: Int, row: Int) {}
                func playError() {}
            }
            let io = Spy(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            for _ in 0..<20 {
                t.start(Songs.playable[1])
                t.startFreePlay()                       // immediately, before the phrase task has run
                try? await Task.sleep(for: .milliseconds(30))
            }
            check(io.lit == PadKey.all, "free play right after Start leaves all 16 pads lit")
            // Hammer the same pad quickly; it must end up lit.
            for _ in 0..<30 { t.handlePress(4, row: 1); try? await Task.sleep(for: .milliseconds(2)) }
            try? await Task.sleep(for: .milliseconds(100))
            check(io.lit == PadKey.all, "rapid presses in free play end with all pads lit")
        }

        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
        return failures == 0
    }
}
