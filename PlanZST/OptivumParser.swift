import Foundation

/// Parser stron planu lekcji z programu VULCAN Optivum (lista.html, plany/oN.html).
/// Bez zewnętrznych bibliotek: strony Optivum mają stały, prosty układ.
enum OptivumParser {

    // MARK: - Lista klas

    static func parseClassList(html: String, baseURL: URL) -> [ClassRef] {
        var seen = Set<String>()
        return matches(#"<a\b[^>]*href\s*=\s*"([^"]*\bo\d+\.html)"[^>]*>(.*?)</a>"#, in: html).compactMap { m in
            let name = text(m[2])
            guard !name.isEmpty, let url = URL(string: m[1], relativeTo: baseURL)?.absoluteURL.absoluteString,
                  seen.insert(url).inserted else { return nil }
            return ClassRef(name: name, url: url)
        }
    }

    // MARK: - Plan klasy

    static func parseClassPlan(html: String, className: String) throws -> ClassPlan {
        guard let table = matches(#"<table\b[^>]*class\s*=\s*"?tabela\b[^>]*>(.*?)</table>"#, in: html).first?[1] else {
            throw ParseError.noTable
        }
        let validFrom = matches(#"Obowiązuje od:\s*([\d.]+)"#, in: html).first?[1] ?? ""
        let rows = matches(#"<tr\b[^>]*>(.*?)</tr>"#, in: table).map { $0[1] }
        let headerCount = rows.first.map { matches(#"<th\b"#, in: $0).count } ?? 7
        let dayCount = min(max(headerCount - 2, 1), 7)

        var slots: [Slot] = []
        var days: [[[Lesson]]] = Array(repeating: [], count: dayCount)
        for row in rows {
            guard let nrRaw = matches(#"<td\b[^>]*class\s*=\s*"?nr\b[^>]*>(.*?)</td>"#, in: row).first?[1],
                  let nr = Int(text(nrRaw)),
                  let gRaw = matches(#"<td\b[^>]*class\s*=\s*"?g\b[^>]*>(.*?)</td>"#, in: row).first?[1]
            else { continue }
            let hours = text(gRaw).replacingOccurrences(of: " ", with: "").split(separator: "-").map(String.init)
            guard hours.count == 2 else { continue }
            slots.append(Slot(nr: nr, start: hours[0], end: hours[1]))
            let cells = matches(#"<td\b[^>]*class\s*=\s*"?l\b[^>]*>(.*?)</td>"#, in: row).map { $0[1] }
            for d in 0..<dayCount {
                days[d].append(d < cells.count ? parseCell(cells[d]) : [])
            }
        }
        return ClassPlan(className: className, validFrom: validFrom, slots: slots, days: days)
    }

    /// Komórka: każda lekcja zaczyna się od elementu class="p" (przedmiot), po nim "n" (nauczyciel) i "s" (sala).
    static func parseCell(_ html: String) -> [Lesson] {
        let tokens = matches(#"<(span|a)\b[^>]*class\s*=\s*"?(p|n|s)\b[^>]*>(.*?)</\1>"#, in: html)
        if !tokens.contains(where: { $0[2] == "p" }) {
            let t = text(html)
            return t.isEmpty ? [] : [lesson(t)]
        }
        var out: [Lesson] = []
        for t in tokens {
            let value = text(t[3])
            switch t[2] {
            case "p": out.append(lesson(value))
            case "n": if var l = out.popLast() { if l.teacher.isEmpty { l.teacher = value }; out.append(l) }
            default: if var l = out.popLast() { if l.room.isEmpty { l.room = value }; out.append(l) }
            }
        }
        return out
    }

    private static func lesson(_ raw: String) -> Lesson {
        if let m = matches(#"^(.*?)-(\d+)/(\d+)$"#, in: raw).first {
            return Lesson(subject: m[1], group: Int(m[2]), groupsOf: Int(m[3]))
        }
        return Lesson(subject: raw)
    }

    // MARK: - Aktualny plan ze strony szkoły

    /// Wybiera plan z najpóźniejszą datą „od” nie późniejszą niż dziś
    /// (jeśli wszystkie są w przyszłości, najwcześniejszy). Zwraca adres katalogu z „/” na końcu.
    static func findCurrentPlan(html: String, pageURL: URL, today: Date = Date()) -> String? {
        let cal = Calendar(identifier: .gregorian)
        let todayKey = dateKey(cal.dateComponents([.year, .month, .day], from: today))
        var candidates: [(Int, String)] = []
        for m in matches(#"<a\b[^>]*href\s*=\s*"([^"]*pliki/plany/(\d{4})\.(\d{2})\.(\d{2})/index\.html)"[^>]*>(.*?)</a>"#, in: html) {
            guard let url = URL(string: m[1], relativeTo: pageURL)?.absoluteURL.absoluteString else { continue }
            let key: Int
            if let d = matches(#"od\s+(\d{1,2})\.(\d{1,2})\.(\d{4})"#, in: text(m[5])).first {
                key = Int(d[3])! * 10000 + Int(d[2])! * 100 + Int(d[1])!
            } else {
                key = Int(m[2])! * 10000 + Int(m[3])! * 100 + Int(m[4])!
            }
            candidates.append((key, String(url.dropLast("index.html".count))))
        }
        let past = candidates.filter { $0.0 <= todayKey }
        return (past.max { $0.0 < $1.0 } ?? candidates.min { $0.0 < $1.0 })?.1
    }

    private static func dateKey(_ c: DateComponents) -> Int { c.year! * 10000 + c.month! * 100 + c.day! }

    // MARK: - Pomocnicze

    enum ParseError: LocalizedError {
        case noTable
        var errorDescription: String? { "Nie znaleziono tabeli planu na stronie" }
    }

    /// Wszystkie dopasowania wyrażenia (bez rozróżniania wielkości liter, kropka obejmuje nowe linie).
    static func matches(_ pattern: String, in s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    /// Tekst bez znaczników HTML, z rozwiniętymi encjami i znormalizowanymi spacjami.
    static func text(_ html: String) -> String {
        var s = html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'"]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v, options: .caseInsensitive) }
        for m in matches(#"&#(x?)([0-9a-f]+);"#, in: s) {
            if let code = UInt32(m[2], radix: m[1].isEmpty ? 10 : 16), let u = Unicode.Scalar(code) {
                s = s.replacingOccurrences(of: m[0], with: String(Character(u)))
            }
        }
        s = s.replacingOccurrences(of: "\u{a0}", with: " ")
        return s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Strony Optivum bywają w UTF-8, ISO-8859-2 albo Windows-1250.
    static func decode(_ data: Data) -> String {
        let head = String(decoding: data.prefix(2048), as: UTF8.self).lowercased()
        if head.contains("iso-8859-2"), let s = String(data: data, encoding: String.Encoding(rawValue: 0x8000_0202)) { return s }
        if head.contains("windows-1250"), let s = String(data: data, encoding: .windowsCP1250) { return s }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1250)
            ?? String(decoding: data, as: UTF8.self)
    }
}
