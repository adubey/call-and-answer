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
        // A chunk fits if it has at most m notes, or is one repeated note (C C, C C C).
        func fits(_ m: Int) -> ([Int]) -> Bool {
            { $0.count <= m || (Set($0).count == 1 && $0.count <= 3) }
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
            check(chunks.flatMap { $0 } == song.phrases.flatMap { $0 } && chunks.allSatisfy(fits(2)),
                  "\(song.title): split into chunks of at most 2 without changing the tune")
            for phrase in chunks {
                let ok = await waitFor(t, .listening)
                check(ok, "\(song.title): listening before phrase \(phrase)")
                if !ok { break }
                for n in phrase { t.handlePress(n) }
                _ = await waitFor(t, .celebrating)
            }
            let done = await waitFor(t, .idle)
            check(done && io.errors == 0, "\(song.title): finished with \(io.errors) errors")
            check(song.phrases.allSatisfy { !$0.isEmpty && $0.allSatisfy { (1...8).contains($0) } },
                  "\(song.title): all notes within 1...8")
            check(song.phrases.allSatisfy { $0.count <= 4 }, "\(song.title): authored phrases have at most 4 notes")
            for m in 3...4 {
                let c = song.chunked(maxNotes: m)
                check(c.flatMap { $0 } == song.phrases.flatMap { $0 } && c.allSatisfy(fits(m)),
                      "\(song.title): chunks of at most \(m)")
            }
        }

        // 2. Too many wrong presses -> error sound and the phrase is replayed.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            let song = Songs.all.first { $0.id == "twinkle" }!
            t.start(song)
            _ = await waitFor(t, .listening)
            for _ in 0..<3 { t.handlePress(8) }        // first phrase is [1,1]; 8 is wrong
            check(t.mode == .demo, "3 wrong presses -> app takes over to replay")
            _ = await waitFor(t, .listening)
            check(io.errors == 1, "error sound played once")
            check(t.phraseIndex == 0, "replays the same phrase")
            t.handlePress(1); t.handlePress(1)
            _ = await waitFor(t, .celebrating)
            check(t.mode == .celebrating, "then accepts the right answer")
        }

        // 3. Fewer wrong presses than the limit are forgiven.
        do {
            let io = MockIO(); let t = Trainer(); t.io = io; t.timeScale = 0.02
            t.start(Songs.all.first { $0.id == "twinkle" }!)
            _ = await waitFor(t, .listening)
            t.handlePress(8); t.handlePress(1); t.handlePress(3); t.handlePress(1)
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

        // 5. Repeated notes are never split apart; lone notes are used instead.
        do {
            let twinkle = Songs.playable.first { $0.id == "twinkle" }!
            let c = twinkle.chunked(maxNotes: 2)
            check(c == [[1, 1], [5, 5], [6, 6], [5], [4, 4], [3, 3], [2, 2], [1]],
                  "Twinkle at 2 notes keeps repeated notes together: \(c)")
            let hot = Songs.playable.first { $0.id == "hotcross" }!.chunked(maxNotes: 2)
            check(hot == [[3, 2], [1], [3, 2], [1], [1, 1], [1, 1], [2, 2], [2, 2], [3, 2], [1]],
                  "Hot Cross Buns at 2 notes: \(hot)")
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
            t.handlePress(1, row: 1); t.handlePress(1, row: 0)     // first phrase is [1, 1]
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
