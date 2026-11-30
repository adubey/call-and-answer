import SwiftUI

/// The two rows of 8 drum pads. The top row of the Launchkey MK2 (left to right = low C to high C),
/// matching the toy xylophone: violet is the lowest note, crimson the highest.
enum Pads {
    /// Basic-mode note numbers for the top row of pads (from the Programmer's Reference).
    static let notes: [UInt8] = [40, 41, 42, 43, 48, 49, 50, 51]

    /// Launchkey colour-table indexes (0-127), degree 1...8. Adjust here if a color
    /// looks off on your unit; the "Show pad colors" button re-lights them.
    static let ledColors: [UInt8] = [81, 45, 90, 21, 13, 96, 5, 57]

    static let colorNames = ["Violet", "Blue", "Teal", "Green", "Yellow", "Orange", "Red", "Crimson"]
    static let noteNames = ["C", "D", "E", "F", "G", "A", "B", "C"]

    /// On-screen approximations of the LED colors.
    static let screenColors: [Color] = [
        Color(red: 0.60, green: 0.22, blue: 1.00),
        Color(red: 0.10, green: 0.30, blue: 1.00),
        Color(red: 0.00, green: 0.80, blue: 0.72),
        Color(red: 0.10, green: 0.82, blue: 0.15),
        Color(red: 1.00, green: 0.90, blue: 0.00),
        Color(red: 1.00, green: 0.55, blue: 0.00),
        Color(red: 1.00, green: 0.12, blue: 0.08),
        Color(red: 0.86, green: 0.08, blue: 0.26),
    ]

    /// The bottom row of 8 pads (Basic-mode note numbers): same notes and colors, piano sound.
    static let bottomNotes: [UInt8] = [36, 37, 38, 39, 44, 45, 46, 47]
    static let rowNames = ["Xylophone", "Piano"]

    static func notes(row: Int) -> [UInt8] { row == 0 ? notes : bottomNotes }

    /// Pad note number -> (row 0 = top / 1 = bottom, degree 1...8), or nil for other pads.
    static func pad(forNote note: UInt8) -> (row: Int, degree: Int)? {
        if let i = notes.firstIndex(of: note) { return (0, i + 1) }
        if let i = bottomNotes.firstIndex(of: note) { return (1, i + 1) }
        return nil
    }
}

/// One pad: row 0 = top (xylophone), row 1 = bottom (piano); degree 1...8.
struct PadKey: Hashable {
    let row: Int
    let degree: Int
    static let all: Set<PadKey> = Set((0...1).flatMap { r in (1...8).map { PadKey(row: r, degree: $0) } })
}
