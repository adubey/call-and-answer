import CoreMIDI
import Foundation

/// Talks to a Novation Launchkey MK2 in Basic mode:
///  - pad presses arrive as note-on messages on the "MIDI" port
///  - pad LED colors are set by sending note-on (channel 16) to the "InControl" port
/// See the Launchkey MK2 Programmer's Reference Guide.
final class Launchkey {
    /// Called (on a CoreMIDI thread) with row (0 top, 1 bottom) and degree 1...8 when a pad is pressed.
    var onPadPress: ((_ row: Int, _ degree: Int) -> Void)?
    /// Called on the main thread when the connection state changes.
    var onStatus: ((_ connected: Bool, _ text: String) -> Void)?

    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef()
    private var outPort = MIDIPortRef()
    private var ledDestination: MIDIEndpointRef = 0
    private var connectedSources: [MIDIEndpointRef] = []
    private var wasConnected = false

    init() {
        MIDIClientCreateWithBlock("CallAndAnswer" as CFString, &client) { [weak self] note in
            if note.pointee.messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.rescan() }
            }
        }
        MIDIInputPortCreateWithBlock(client, "Launchkey In" as CFString, &inPort) { [weak self] list, _ in
            self?.handle(list)
        }
        MIDIOutputPortCreate(client, "Launchkey Out" as CFString, &outPort)
        rescan()
    }

    // MARK: Endpoints

    private func displayName(_ obj: MIDIObjectRef) -> String {
        var s: Unmanaged<CFString>?
        MIDIObjectGetStringProperty(obj, kMIDIPropertyDisplayName, &s)
        return (s?.takeRetainedValue() as String?) ?? ""
    }

    func rescan() {
        for src in connectedSources { MIDIPortDisconnectSource(inPort, src) }
        connectedSources.removeAll()
        ledDestination = 0

        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            let name = displayName(src)
            if name.lowercased().contains("launchkey") {
                MIDIPortConnectSource(inPort, src, nil)
                connectedSources.append(src)
                names.append(name)
            }
        }
        for i in 0..<MIDIGetNumberOfDestinations() {
            let dst = MIDIGetDestination(i)
            let name = displayName(dst).lowercased()
            if name.contains("launchkey") && name.contains("incontrol") {
                ledDestination = dst
            }
        }

        let connected = !connectedSources.isEmpty
        let text: String
        if !connected {
            text = "No Launchkey found. Plug it in, or click the on-screen pads."
        } else if ledDestination == 0 {
            text = "Launchkey found, but not its InControl port (pad colors unavailable)."
        } else {
            text = "Launchkey connected"
        }
        if connected && ledDestination != 0 && !wasConnected {
            // Make sure the pads are in Basic mode (Extended Mode Offline), then clear the LEDs.
            send([0x9F, 0x0C, 0x00])
            send([0xBF, 0x00, 0x00])
        }
        wasConnected = connected && ledDestination != 0
        onStatus?(connected, text)
    }

    // MARK: Input

    private func handle(_ list: UnsafePointer<MIDIPacketList>) {
        for packet in list.unsafeSequence() {
            let length = Int(packet.pointee.length)
            withUnsafeBytes(of: packet.pointee.data) { raw in
                var i = 0
                while i < length {
                    let status = raw[i]
                    if status & 0xF0 == 0x90, i + 2 < length {
                        let note = raw[i + 1], velocity = raw[i + 2]
                        if velocity > 0, let pad = Pads.pad(forNote: note) {
                            onPadPress?(pad.row, pad.degree)
                        }
                        i += 3
                    } else {
                        i += 1
                    }
                }
            }
        }
    }

    // MARK: LEDs

    func setPad(row: Int, degree: Int, colorIndex: UInt8) {
        guard (0...1).contains(row), (1...8).contains(degree) else { return }
        send([0x9F, Pads.notes(row: row)[degree - 1], colorIndex])
    }

    func setPad(row: Int, degree: Int, lit: Bool) {
        setPad(row: row, degree: degree, colorIndex: lit ? Pads.ledColors[degree - 1] : 0)
    }

    /// Sends the whole intended LED state (16 small messages).
    func setAll(lit: Set<PadKey>) {
        for key in PadKey.all.sorted(by: { ($0.row, $0.degree) < ($1.row, $1.degree) }) {
            setPad(row: key.row, degree: key.degree, lit: lit.contains(key))
        }
    }

    func allOff() { setAll(lit: []) }

    private func send(_ bytes: [UInt8]) {
        guard ledDestination != 0 else { return }
        let size = 256
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { raw.deallocate() }
        let list = raw.assumingMemoryBound(to: MIDIPacketList.self)
        let packet = MIDIPacketListInit(list)
        _ = MIDIPacketListAdd(list, size, packet, 0, bytes.count, bytes)
        MIDISend(outPort, ledDestination, list)
    }
}
