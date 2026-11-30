import Foundation

/// What the trainer needs from the outside world (pads, speakers). Mocked in the self-test.
@MainActor
protocol TrainerIO: AnyObject {
    func showPad(row: Int, degree: Int, lit: Bool)
    func showAllPads(lit: Bool)
    func playNote(_ degree: Int, row: Int)
    func playError()
}

/// The call-and-answer logic: play a phrase, wait for the child to echo it,
/// move on when they get it, replay (with an "error" sound) after too many mistakes.
@MainActor
final class Trainer: ObservableObject {
    enum Mode { case idle, demo, listening, celebrating }

    @Published private(set) var mode: Mode = .idle
    @Published private(set) var song: Song?
    @Published private(set) var phraseIndex = 0
    @Published private(set) var message = "Pick a song, then press Start."
    @Published private(set) var isFreePlay = false

    weak var io: TrainerIO?

    /// Most notes the app plays at once. Songs are re-split to fit when started.
    var maxNotes = 2
    /// Seconds per note when the app plays a phrase.
    var noteInterval = 0.6
    /// Wrong presses allowed in one attempt before the error sound and a replay.
    var mistakeLimit = 3
    /// Replay the phrase if the child does nothing for this long.
    var idleReplaySeconds = 20.0
    /// Multiplies every pause; the self-test shrinks it.
    var timeScale = 1.0

    private var task: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    private var phrases: [[Int]] = []
    private var expected: [Int] = []
    private var position = 0
    private var mistakes = 0
    private var blinkTokens: [PadKey: Int] = [:]

    var isRunning: Bool { mode != .idle }
    var phraseCount: Int { phrases.count }

    // MARK: Controls

    func start(_ song: Song) {
        cancelAll()
        self.song = song
        isFreePlay = false
        phrases = song.chunked(maxNotes: maxNotes)
        phraseIndex = 0
        runPhrase(afterError: false)
    }

    /// Free play: no song, the child just presses the colors.
    func startFreePlay() {
        cancelAll()
        mode = .idle
        song = nil
        phrases = []
        phraseIndex = 0
        isFreePlay = true
        message = "Free play! Press any color."
        io?.showAllPads(lit: true)
    }

    func stop() {
        cancelAll()
        mode = .idle
        isFreePlay = false
        message = "Stopped. Pick a song, then press Start."
        io?.showAllPads(lit: true)
    }

    /// A pad was pressed (hardware or on-screen). `degree` is 1...8; `row` 0 = top (xylophone),
    /// 1 = bottom (piano). Either row counts as the same note when answering a song.
    func handlePress(_ degree: Int, row: Int = 0) {
        switch mode {
        case .idle:                            // free play: sound + a quick blink of the pad
            io?.playNote(degree, row: row)
            // Blink the pad. Only the most recent press for this pad turns it back on.
            let key = PadKey(row: row, degree: degree)
            let token = (blinkTokens[key] ?? 0) + 1
            blinkTokens[key] = token
            io?.showPad(row: row, degree: degree, lit: false)
            Task { [weak self] in
                guard let self, await self.pause(0.15) else { return }
                if self.blinkTokens[key] == token, self.mode == .idle {
                    self.io?.showPad(row: row, degree: degree, lit: true)
                }
            }
        case .demo, .celebrating:
            break                              // ignore while the app is "talking"
        case .listening:
            io?.playNote(degree, row: row)
            if degree == expected[position] {
                position += 1
                armIdleTimer()
                if position == expected.count { phraseComplete() }
            } else {
                mistakes += 1
                armIdleTimer()
                if mistakes >= mistakeLimit { runPhrase(afterError: true) }
            }
        }
    }

    // MARK: Flow

    private func cancelAll() {
        task?.cancel(); task = nil
        idleTask?.cancel(); idleTask = nil
    }

    private func pause(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(for: .seconds(seconds * timeScale)); return true }
        catch { return false }
    }

    private func runPhrase(afterError: Bool) {
        guard song != nil, phraseIndex < phrases.count else { return }
        cancelAll()
        mode = .demo
        message = afterError ? "Let's try again. Listen..." : "Listen..."
        let notes = phrases[phraseIndex]
        expected = notes
        task = Task { [weak self] in
            // A task cancelled before it first runs (Stop / Free Play pressed at the same
            // moment) must not touch the pads.
            guard let self, !Task.isCancelled else { return }
            self.io?.showAllPads(lit: false)
            if afterError {
                self.io?.playError()
                guard await self.pause(0.9) else { return }
            } else {
                guard await self.pause(0.5) else { return }
            }
            for n in notes {
                self.io?.showPad(row: 0, degree: n, lit: true)
                self.io?.playNote(n, row: 0)
                guard await self.pause(self.noteInterval * 0.7) else { return }
                self.io?.showPad(row: 0, degree: n, lit: false)
                guard await self.pause(self.noteInterval * 0.3) else { return }
            }
            guard await self.pause(0.2) else { return }
            self.beginListening()
        }
    }

    private func beginListening() {
        mode = .listening
        position = 0
        mistakes = 0
        message = "Your turn!"
        io?.showAllPads(lit: true)
        armIdleTimer()
    }

    private func armIdleTimer() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            guard let self else { return }
            guard await self.pause(self.idleReplaySeconds) else { return }
            if self.mode == .listening { self.runPhrase(afterError: false) }
        }
    }

    private func phraseComplete() {
        idleTask?.cancel(); idleTask = nil
        mode = .celebrating
        message = "Great job!"
        task = Task { [weak self] in
            guard let self else { return }
            // No "correct" jingle: it talked over the song. Just a quick silent flash.
            guard await self.pause(0.25) else { return }
            for _ in 0..<2 {
                self.io?.showAllPads(lit: false)
                guard await self.pause(0.12) else { return }
                self.io?.showAllPads(lit: true)
                guard await self.pause(0.12) else { return }
            }
            guard await self.pause(0.5) else { return }
            self.phraseIndex += 1
            if self.phraseIndex >= self.phraseCount {
                self.finishSong()
            } else {
                self.runPhrase(afterError: false)
            }
        }
    }

    private func finishSong() {
        mode = .idle
        message = "You played the whole song! Pick another one."
        io?.showAllPads(lit: true)
    }
}
