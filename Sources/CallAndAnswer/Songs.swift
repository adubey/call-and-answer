import Foundation

/// Notes are scale degrees of the C major octave on the toy xylophone:
/// 1=C(low, violet) 2=D 3=E 4=F 5=G 6=A 7=B 8=C(high, crimson).
///
/// Each song is split into phrases. The app plays one phrase, the child plays it back,
/// then the next phrase. Phrases are at most 4 notes (8 was too many for a preschooler).
struct Song: Identifiable, Hashable {
    let id: String
    let title: String
    let phrases: [[Int]]

    /// The phrases re-split into easy groups of at most `maxNotes` notes, except that a run
    /// of the same note (C C, or C C C) is never broken apart, so some groups are a single
    /// repeated pair or triple, or even one lone note. A phrase like G F F E D at 2 notes
    /// becomes [G] [F F] [E D] rather than [G F] [F E] [D].
    func chunked(maxNotes m: Int) -> [[Int]] {
        phrases.flatMap { phrase -> [[Int]] in
            // 1. group consecutive repeats into runs
            var runs: [[Int]] = []
            for n in phrase {
                if runs.last?.first == n { runs[runs.count - 1].append(n) } else { runs.append([n]) }
            }
            // 2. only very long runs get split (evenly)
            let longest = max(m, 3)
            runs = runs.flatMap { run -> [[Int]] in
                guard run.count > longest else { return [run] }
                let parts = (run.count + longest - 1) / longest
                let base = run.count / parts, extra = run.count % parts
                return (0..<parts).map { Array(repeating: run[0], count: base + ($0 < extra ? 1 : 0)) }
            }
            // 3. pack runs into groups of at most m notes, never splitting a run
            var groups: [[Int]] = [], cur: [Int] = []
            for run in runs {
                if cur.isEmpty { cur = run }
                else if cur.count + run.count <= m { cur += run }
                else { groups.append(cur); cur = run }
            }
            if !cur.isEmpty { groups.append(cur) }
            return groups
        }
    }
}

enum Songs {
    static let freePlayID = "freeplay"
    static let freePlay = Song(id: freePlayID, title: "Free Play", phrases: [])
    static var all: [Song] { [freePlay] + playable }

    static let playable: [Song] = [
        Song(id: "scale", title: "Up and Down the Colors", phrases: [
            [1, 2, 3, 4], [5, 6, 7, 8], [8, 7, 6, 5], [4, 3, 2, 1],
        ]),
        Song(id: "twinkle", title: "Twinkle, Twinkle, Little Star", phrases: [
            [1, 1],                    // Twinkle twinkle
            [5, 5],                    // little star
            [6, 6],                    // how I wonder
            [5, 4, 4],                 // what you are: one easy step down...
            [3, 3],
            [2, 2, 1],
        ]),
        Song(id: "twinkle-full", title: "Twinkle, Twinkle (whole song)", phrases: [
            [1, 1], [5, 5], [6, 6], [5, 4, 4], [3, 3], [2, 2, 1],
            [5, 5, 4, 4], [3, 3, 2],           // up above the world so high
            [5, 5, 4, 4], [3, 3, 2],           // like a diamond in the sky
            [1, 1], [5, 5], [6, 6], [5, 4, 4], [3, 3], [2, 2, 1],
        ]),
        Song(id: "mary", title: "Mary Had a Little Lamb", phrases: [
            [3, 2, 1, 2], [3, 3, 3],
            [2, 2, 2], [3, 5, 5],
            [3, 2, 1, 2], [3, 3, 3, 3],
            [2, 2], [3, 2, 1],
        ]),
        Song(id: "hotcross", title: "Hot Cross Buns", phrases: [
            [3, 2, 1], [3, 2, 1], [1, 1, 1, 1], [2, 2, 2, 2], [3, 2, 1],
        ]),
        Song(id: "row", title: "Row, Row, Row Your Boat", phrases: [
            [1, 1, 1], [2, 3], [3, 2, 3], [4, 5],
            [8, 8, 8], [5, 5, 5], [3, 3, 3], [1, 1, 1],
            [5, 4, 3], [2, 1],
        ]),
        Song(id: "macdonald", title: "Old MacDonald", phrases: [
            [1, 1, 1, 5], [6, 6, 5], [3, 3, 2], [2, 1],
        ]),
        Song(id: "ode", title: "Ode to Joy", phrases: [
            [3, 3, 4, 5], [5, 4, 3, 2], [1, 1, 2, 3], [3, 2, 2],
            [3, 3, 4, 5], [5, 4, 3, 2], [1, 1, 2, 3], [2, 1, 1],
        ]),
    ]
}
