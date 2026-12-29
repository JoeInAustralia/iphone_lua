import Foundation

/// Names and numbers of notes, chords and scales, for the `music` library.
/// Notes are numbered in semitones as in MIDI: middle C, "C4", is 60.
enum LuaNote {
    private static let letters = Array("CDEFGAB")
    private static let steps = [0, 2, 4, 5, 7, 9, 11]
    /// Notes that can be named and played.
    static let range = 12.0...127.0

    /// A note's letter (from C) and accidental, and what comes after them.
    private static func parse(_ text: some StringProtocol) -> (letter: Int, accidental: Int, rest: Substring)? {
        var rest = Substring(text)
        guard let first = rest.popFirst()?.uppercased().first, let letter = letters.firstIndex(of: first) else { return nil }
        guard let sign = rest.first, "#♯b♭".contains(sign) else { return (letter, 0, rest) }
        return (letter, "#♯".contains(sign) ? 1 : -1, rest.dropFirst())
    }

    private static func number(_ letter: Int, _ accidental: Int, _ octave: Int) -> Int {
        (octave + 1) * 12 + steps[letter] + accidental
    }

    /// The number of a note such as "C5", "F#4" or "Bb"; `nil` when it is not
    /// one. Without an octave it is in the one given.
    static func number(of name: some StringProtocol, octave: Int = 4) -> Int? {
        guard let note = parse(name) else { return nil }
        guard !note.rest.isEmpty else { return number(note.letter, note.accidental, octave) }
        guard note.rest.count == 1, let octave = Int(note.rest), (0...9).contains(octave) else { return nil }
        return number(note.letter, note.accidental, octave)
    }

    /// The name of a number, with sharps.
    static func name(of number: Int) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        return names[((number % 12) + 12) % 12] + "\(number / 12 - 1)"
    }

    /// In hertz, tuned to A4 = 440 Hz.
    static func frequency(of number: Double) -> Double { 440 * pow(2, (number - 69) / 12) }

    /// A step above the first note of a chord or scale: how many letters, and
    /// how many semitones.
    private typealias Interval = (degree: Int, semitones: Int)

    private static func intervals(_ text: String) -> [Interval] {
        let natural = [0, 2, 4, 5, 7, 9, 11]
        return text.split(separator: " ").map { word in
            let sharps = word.prefix { $0 == "#" }.count, flats = word.prefix { $0 == "b" }.count
            let degree = Int(word.dropFirst(sharps + flats))! - 1
            return (degree, natural[degree % 7] + degree / 7 * 12 + sharps - flats)
        }
    }

    /// The chords by what follows the letter.
    private static let chords: [String: String] = [
        "": "1 3 5", "m": "1 b3 5", "5": "1 5", "dim": "1 b3 b5", "aug": "1 3 #5",
        "sus2": "1 2 5", "sus4": "1 4 5", "6": "1 3 5 6", "m6": "1 b3 5 6",
        "7": "1 3 5 b7", "maj7": "1 3 5 7", "m7": "1 b3 5 b7", "dim7": "1 b3 b5 bb7", "m7b5": "1 b3 b5 b7",
        "7sus4": "1 4 5 b7", "add9": "1 3 5 9", "9": "1 3 5 b7 9", "maj9": "1 3 5 7 9", "m9": "1 b3 5 b7 9",
    ]
    static let scales: [(name: String, notes: String)] = [
        ("major", "1 2 3 4 5 6 7"), ("minor", "1 2 b3 4 5 b6 b7"),
        ("harmonic_minor", "1 2 b3 4 5 b6 7"), ("melodic_minor", "1 2 b3 4 5 6 7"),
        ("pentatonic", "1 2 3 5 6"), ("minor_pentatonic", "1 b3 4 5 b7"), ("blues", "1 b3 4 b5 5 b7"),
        ("dorian", "1 2 b3 4 5 6 b7"), ("phrygian", "1 b2 b3 4 5 b6 b7"), ("lydian", "1 2 3 #4 5 6 7"),
        ("mixolydian", "1 2 3 4 5 6 b7"), ("locrian", "1 b2 b3 4 b5 b6 b7"),
        ("whole_tone", "1 2 3 #4 #5 b7"), ("chromatic", "1 #1 2 #2 3 4 #4 5 #5 6 #6 7"),
    ]

    /// The names of notes above a root, each with the letter that belongs to
    /// it: E minor has a G, F major a Bb.
    private static func spell(_ intervals: [Interval], letter: Int, accidental: Int, octave: Int) throws -> [String] {
        let root = number(letter, accidental, octave)
        return try intervals.map { interval in
            let place = letter + interval.degree
            let sounding = root + interval.semitones
            let sign = sounding - number(place % 7, 0, octave + place / 7)
            guard range.contains(Double(sounding)) else {
                throw LuaServiceError("the notes go beyond the highest one, G9")
            }
            guard abs(sign) <= 1, octave + place / 7 <= 9 else { return name(of: sounding) }
            return "\(letters[place % 7])\(sign == 0 ? "" : sign > 0 ? "#" : "b")\(octave + place / 7)"
        }
    }

    /// The notes of a chord such as "Am7".
    static func chord(_ name: some StringProtocol, octave: Int) throws -> [String] {
        guard let root = parse(name), let notes = chords[String(root.rest)] else {
            throw LuaServiceError("there is no chord '\(name)' (use a letter from A to G, # or b if need be, and nothing "
                                  + "or one of \(chords.keys.filter { !$0.isEmpty }.sorted().joined(separator: ", ")), as in \"Am7\")")
        }
        return try spell(intervals(notes), letter: root.letter, accidental: root.accidental, octave: octave)
    }

    /// The notes of a scale, with the first one again at the top.
    static func scale(_ name: String, kind: String, octaves: Int) throws -> [String] {
        guard let root = parse(name), let number = number(of: name) else { throw unknown(name) }
        guard let scale = scales.first(where: { $0.name == kind }) else {
            throw LuaServiceError("there is no scale '\(kind)' (use \(scales.map(\.name).joined(separator: ", ")))")
        }
        let octave = (number - root.accidental) / 12 - 1
        let notes = intervals(scale.notes)
        let all = (0..<octaves).flatMap { turn in notes.map { ($0.degree + 7 * turn, $0.semitones + 12 * turn) } }
        return try spell(all + [(7 * octaves, 12 * octaves)], letter: root.letter, accidental: root.accidental,
                         octave: octave)
    }

    static func unknown(_ name: some StringProtocol) -> LuaServiceError {
        LuaServiceError("there is no note '\(name)' (use a letter from A to G, # or b if need be, "
                        + "and an octave from 0 to 9, as in \"C5\" or \"F#4\")")
    }
}
