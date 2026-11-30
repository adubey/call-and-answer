import AppKit
import SwiftUI

/// Wires the trainer to the Launchkey, the speakers, and the on-screen pads.
@MainActor
final class AppModel: ObservableObject, TrainerIO {
    let trainer = Trainer()
    private let synth = Synth()
    private let launchkey = Launchkey()

    @Published private(set) var litPads: Set<PadKey> = PadKey.all
    @Published private(set) var controllerConnected = false
    @Published private(set) var controllerStatus = "Looking for Launchkey..."

    init() {
        trainer.io = self
        launchkey.onPadPress = { [weak self] row, degree in
            Task { @MainActor in self?.trainer.handlePress(degree, row: row) }
        }
        launchkey.onStatus = { [weak self] connected, text in
            Task { @MainActor in
                guard let self else { return }
                self.controllerConnected = connected
                self.controllerStatus = text
                self.showAllPads(lit: true)
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [launchkey] _ in launchkey.allOff() }
        launchkey.rescan()
        // Safety net: keep re-sending the intended LED state, so a dropped message
        // (or the controller resetting its LEDs) can never leave pads dark for long.
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.controllerConnected else { return }
                self.launchkey.setAll(lit: self.litPads)
            }
        }
    }

    // MARK: TrainerIO

    func showPad(row: Int, degree: Int, lit: Bool) {
        let key = PadKey(row: row, degree: degree)
        if lit { litPads.insert(key) } else { litPads.remove(key) }
        launchkey.setPad(row: row, degree: degree, lit: lit)
    }

    func showAllPads(lit: Bool) {
        litPads = lit ? PadKey.all : []
        launchkey.setAll(lit: litPads)
    }

    func playNote(_ degree: Int, row: Int) { synth.playNote(degree, row: row) }
    func playError() { synth.playError() }
}
