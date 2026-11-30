import Foundation

/// Turns the raw text of a PDF (one line per printed line) into reading paragraphs for the reader.
/// Only the PDF's own words are used – nothing is rewritten.
public enum PDFText {
    public static func isPDF(_ url: String) -> Bool {
        URL(string: url)?.path.lowercased().hasSuffix(".pdf") == true
    }

    public static func paragraphs(_ raw: String) -> [String] {
        let lines = raw.replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let lengths = lines.map(\.count).filter { $0 > 20 }.sorted()
        let typical = lengths.isEmpty ? 60 : lengths[lengths.count * 3 / 4]
        var out: [String] = []
        var current = ""
        func flush() {
            let p = current.trimmingCharacters(in: .whitespaces)
            // drop page numbers and running heads (very short lines that stand alone)
            if p.count > 3 && !(p.count < 6 && p.allSatisfy { $0.isNumber || $0 == " " || $0 == "-" }) { out.append(p) }
            current = ""
        }
        for line in lines {
            if line.isEmpty { flush(); continue }
            // a page number on its own line
            if line.count < 6, line.allSatisfy({ $0.isNumber || $0 == " " || $0 == "-" }) { continue }
            if current.hasSuffix("-"), let last = current.last, last == "-", line.first?.isLowercase == true {
                current.removeLast(); current += line           // hyphenated word across lines
            } else {
                current += current.isEmpty ? line : " " + line
            }
            // a short line ending a sentence closes the paragraph
            if line.count < typical * 7 / 10, let end = line.last, ".!?:".contains(end) { flush() }
        }
        flush()
        return out
    }
}
