import Foundation

/// Answer checking for cloze and sequence cards (port of static/learn.js).
public enum Answers {
    public static func normalize(_ s: String) -> String {
        let lowered = s.lowercased().replacingOccurrences(of: "ß", with: "ss")
        let folded = lowered.folding(options: [.diacriticInsensitive], locale: nil)
        let parts = folded.unicodeScalars.map { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) ? Character($0) : " " }
        return String(parts).split(separator: " ").joined(separator: " ")
    }

    public static func levenshtein(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a == b { return 0 }
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i]
            for j in 1...b.count {
                cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)))
            }
            prev = cur
        }
        return prev[b.count]
    }

    /// Tolerant check: case, accents, punctuation and small typos are ignored. Alternatives: "1991|1992".
    public static func fuzzyMatch(_ input: String, _ expected: String) -> Bool {
        let got = normalize(input)
        if got.isEmpty { return false }
        return expected.split(separator: "|").contains { alt in
            let want = normalize(String(alt))
            if want.isEmpty { return false }
            let allowed = want.count <= 4 ? 0 : want.count <= 8 ? 1 : 2
            return levenshtein(got, want) <= allowed
        }
    }

    /// Fully right = good, at least 60 % of pairs in order = hard, else again.
    public static func checkSequence(_ order: [Int]) -> (positions: [Bool], grade: Grade) {
        let n = order.count
        var pairs = 0, good = 0
        for i in 0..<n { for j in (i + 1)..<max(i + 1, n) { pairs += 1; if order[i] < order[j] { good += 1 } } }
        let positions = order.enumerated().map { $0.offset == $0.element }
        let ratio = pairs > 0 ? Double(good) / Double(pairs) : 1
        let grade: Grade = positions.allSatisfy { $0 } ? .good : ratio >= 0.6 ? .hard : .again
        return (positions, grade)
    }

    /// A random order that is never already the solution (for 2+ items)
    public static func shuffledOrder(_ n: Int) -> [Int] {
        var order = Array(0..<n)
        guard n >= 2 else { return order }
        repeat { order.shuffle() } while order == Array(0..<n)
        return order
    }
}

/// "Der Krieg begann {{1991}} in {{Slowenien}}." → segments + answers
public struct Cloze: Equatable, Sendable {
    public enum Segment: Equatable, Sendable { case text(String), gap(Int) }
    public var segments: [Segment]
    public var answers: [String]

    public static func parse(_ text: String) -> Cloze {
        var segments: [Segment] = []
        var answers: [String] = []
        var rest = Substring(text)
        while let open = rest.range(of: "{{"), let close = rest.range(of: "}}", range: open.upperBound..<rest.endIndex) {
            if open.lowerBound > rest.startIndex { segments.append(.text(String(rest[rest.startIndex..<open.lowerBound]))) }
            segments.append(.gap(answers.count))
            answers.append(rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces))
            rest = rest[close.upperBound...]
        }
        if !rest.isEmpty { segments.append(.text(String(rest))) }
        return Cloze(segments: segments, answers: answers)
    }

    public var filledIn: String {
        segments.map { seg in
            switch seg { case .text(let t): t; case .gap(let i): "[\(answers[i])]" }
        }.joined()
    }

    /// all gaps right = good, at least half = hard, else again
    public func check(_ inputs: [String]) -> (results: [Bool], grade: Grade) {
        let results = answers.enumerated().map { i, a in Answers.fuzzyMatch(i < inputs.count ? inputs[i] : "", a) }
        let right = results.filter { $0 }.count
        let grade: Grade = right == answers.count ? .good : Double(right) >= Double(answers.count) / 2 ? .hard : .again
        return (results, grade)
    }
}
