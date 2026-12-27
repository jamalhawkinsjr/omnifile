import Foundation
import UIKit

final class DocumentDataEngine {
    static let shared = DocumentDataEngine()
    private init() {}

    // MARK: - Native Document Conversions (TXT, Markdown, HTML, RTF <-> PDF / HTML / RTF / TXT)

    @MainActor
    func convertDocument(
        sourceURL: URL,
        from source: FileFormat,
        to target: FileFormat,
        outputURL: URL
    ) throws -> URL {
        if source == .pdf {
            let text = try PDFEngine.shared.extractText(sourceURL: sourceURL)
            if target == .txt {
                try text.write(to: outputURL, atomically: true, encoding: .utf8)
                return outputURL
            } else if target == .html {
                let escaped = escapeHTML(text).replacingOccurrences(of: "\n", with: "<br/>\n")
                let html = """
                <!DOCTYPE html>
                <html><head><meta charset="utf-8"><style>body{font-family:-apple-system,sans-serif;max-width:760px;margin:32px auto;line-height:1.6;}</style></head>
                <body>\(escaped)</body></html>
                """
                try html.write(to: outputURL, atomically: true, encoding: .utf8)
                return outputURL
            }
        }

        let rawData = try Data(contentsOf: sourceURL)
        let attributed: NSAttributedString

        switch source {
        case .rtf:
            attributed = try NSAttributedString(
                data: rawData,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
        case .html:
            attributed = try NSAttributedString(
                data: rawData,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
            )
        case .md:
            let mdString = String(data: rawData, encoding: .utf8) ?? ""
            let htmlString = simpleMarkdownToHTML(mdString)
            if let htmlData = htmlString.data(using: .utf8),
               let parsed = try? NSAttributedString(
                   data: htmlData,
                   options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue],
                   documentAttributes: nil
               ) {
                attributed = parsed
            } else {
                attributed = NSAttributedString(string: mdString, attributes: [.font: UIFont.systemFont(ofSize: 13)])
            }
        default:
            let plain = String(data: rawData, encoding: .utf8) ?? ""
            attributed = NSAttributedString(string: plain, attributes: [.font: UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)])
        }

        switch target {
        case .pdf:
            let pdfData = renderAttributedStringToPDF(attributed)
            try pdfData.write(to: outputURL, options: .atomic)
            return outputURL
        case .txt, .md:
            try attributed.string.write(to: outputURL, atomically: true, encoding: .utf8)
            return outputURL
        case .rtf:
            let rtfData = try attributed.data(
                from: NSRange(location: 0, length: attributed.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
            )
            try rtfData.write(to: outputURL, options: .atomic)
            return outputURL
        case .html:
            let htmlData = try attributed.data(
                from: NSRange(location: 0, length: attributed.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.html]
            )
            try htmlData.write(to: outputURL, options: .atomic)
            return outputURL
        default:
            throw ConverterEngineError.unsupportedConversion(source.displayName, target.displayName)
        }
    }

    // MARK: - Structured Data Conversion (JSON <-> YAML <-> XML <-> CSV <-> TOML <-> Base64 <-> PDF)

    @MainActor
    func convertStructuredData(
        sourceURL: URL,
        from source: FileFormat,
        to target: FileFormat,
        outputURL: URL
    ) throws -> URL {
        let rawData = try Data(contentsOf: sourceURL)

        if target == .base64 {
            let encoded = rawData.base64EncodedString(options: .lineLength76Characters)
            try encoded.write(to: outputURL, atomically: true, encoding: .utf8)
            return outputURL
        }
        if source == .base64 {
            let cleaned = (String(data: rawData, encoding: .utf8) ?? "").replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            guard let decoded = Data(base64Encoded: cleaned) else {
                throw ConverterEngineError.readFailed("Invalid Base64 input.")
            }
            try decoded.write(to: outputURL, options: .atomic)
            return outputURL
        }

        let text = String(data: rawData, encoding: .utf8) ?? ""
        if target == .pdf || target == .txt {
            return try convertDocument(sourceURL: sourceURL, from: .txt, to: target, outputURL: outputURL)
        }

        // Parse source into universal Swift Any object (Dictionary / Array)
        let parsedObject: Any
        switch source {
        case .json:
            parsedObject = try JSONSerialization.jsonObject(with: rawData, options: [.fragmentsAllowed])
        case .csv:
            parsedObject = parseCSV(text)
        case .yaml, .toml:
            parsedObject = parseKeyValueLines(text, separator: source == .yaml ? ":" : "=")
        case .xml:
            parsedObject = parseSimpleXML(rawData)
        default:
            parsedObject = ["content": text]
        }

        // Serialize to target format
        let outputText: String
        switch target {
        case .json:
            let jsonData = try JSONSerialization.data(withJSONObject: parsedObject, options: [.prettyPrinted, .sortedKeys])
            outputText = String(data: jsonData, encoding: .utf8) ?? "{}"
        case .yaml:
            outputText = serializeToYAML(parsedObject, indent: 0)
        case .xml:
            outputText = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + serializeToXML(parsedObject, tag: "root")
        case .csv:
            outputText = serializeToCSV(parsedObject)
        case .toml:
            outputText = serializeToTOML(parsedObject)
        default:
            throw ConverterEngineError.unsupportedConversion(source.displayName, target.displayName)
        }

        try outputText.write(to: outputURL, atomically: true, encoding: .utf8)
        return outputURL
    }

    // MARK: - Private Render & Data Parsers

    @MainActor
    private func renderAttributedStringToPDF(_ attributed: NSAttributedString) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let printableRect = pageRect.insetBy(dx: 36, dy: 42)
        let formatter = UISimpleTextPrintFormatter(attributedText: attributed)
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(formatter, startingAtPageAt: 0)
        renderer.setValue(NSValue(cgRect: pageRect), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: printableRect), forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, pageRect, nil)
        for pageIndex in 0..<max(renderer.numberOfPages, 1) {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: pageIndex, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return data as Data
    }

    private func simpleMarkdownToHTML(_ md: String) -> String {
        let lines = md.components(separatedBy: .newlines)
        var htmlLines: [String] = []
        for line in lines {
            if line.hasPrefix("### ") {
                htmlLines.append("<h3>\(escapeHTML(String(line.dropFirst(4))))</h3>")
            } else if line.hasPrefix("## ") {
                htmlLines.append("<h2>\(escapeHTML(String(line.dropFirst(3))))</h2>")
            } else if line.hasPrefix("# ") {
                htmlLines.append("<h1>\(escapeHTML(String(line.dropFirst(2))))</h1>")
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                htmlLines.append("<p>&bull; \(escapeHTML(String(line.dropFirst(2))))</p>")
            } else if line.trimmingCharacters(in: .whitespaces).isEmpty {
                htmlLines.append("<br/>")
            } else {
                htmlLines.append("<p>\(escapeHTML(line))</p>")
            }
        }
        return "<html><body style='font-family:-apple-system,sans-serif;font-size:13px;line-height:1.5;'>\(htmlLines.joined(separator: "\n"))</body></html>"
    }

    private func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private func parseCSV(_ text: String) -> [[String: String]] {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let headerLine = lines.first else { return [] }
        let headers = headerLine.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
        var rows: [[String: String]] = []
        for line in lines.dropFirst() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
            var dict: [String: String] = [:]
            for (idx, h) in headers.enumerated() {
                dict[h] = idx < cols.count ? cols[idx] : ""
            }
            rows.append(dict)
        }
        return rows
    }

    private func parseKeyValueLines(_ text: String, separator: Character) -> [String: Any] {
        var result: [String: Any] = [:]
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix("[") { continue }
            guard let idx = trimmed.firstIndex(of: separator) else { continue }
            let key = String(trimmed[..<idx]).trimmingCharacters(in: .whitespaces)
            let val = String(trimmed[trimmed.index(after: idx)...]).trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if let num = Int(val) {
                result[key] = num
            } else if val.lowercased() == "true" || val.lowercased() == "false" {
                result[key] = (val.lowercased() == "true")
            } else {
                result[key] = val
            }
        }
        return result
    }

    private func parseSimpleXML(_ data: Data) -> [String: Any] {
        let delegate = SimpleXMLCollector()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.result
    }

    private func serializeToYAML(_ obj: Any, indent: Int) -> String {
        let pad = String(repeating: "  ", count: indent)
        if let dict = obj as? [String: Any] {
            return dict.keys.sorted().map { key in
                let val = dict[key]!
                if val is [String: Any] || val is [Any] {
                    return "\(pad)\(key):\n\(serializeToYAML(val, indent: indent + 1))"
                } else {
                    return "\(pad)\(key): \(val)"
                }
            }.joined(separator: "\n")
        } else if let arr = obj as? [Any] {
            return arr.map { item in
                if item is [String: Any] || item is [Any] {
                    return "\(pad)-\n\(serializeToYAML(item, indent: indent + 1))"
                } else {
                    return "\(pad)- \(item)"
                }
            }.joined(separator: "\n")
        }
        return "\(pad)\(obj)"
    }

    private func serializeToXML(_ obj: Any, tag: String) -> String {
        let cleanTag = tag.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        if let dict = obj as? [String: Any] {
            let body = dict.keys.sorted().map { serializeToXML(dict[$0]!, tag: $0) }.joined(separator: "\n")
            return "<\(cleanTag)>\n\(body)\n</\(cleanTag)>"
        } else if let arr = obj as? [Any] {
            let body = arr.map { serializeToXML($0, tag: "item") }.joined(separator: "\n")
            return "<\(cleanTag)>\n\(body)\n</\(cleanTag)>"
        }
        return "<\(cleanTag)>\(escapeHTML("\(obj)"))</\(cleanTag)>"
    }

    private func serializeToCSV(_ obj: Any) -> String {
        if let arr = obj as? [[String: Any]], !arr.isEmpty {
            let headers = Array(Set(arr.flatMap { $0.keys })).sorted()
            var lines = [headers.joined(separator: ",")]
            for row in arr {
                let values = headers.map { key -> String in
                    let raw = "\(row[key] ?? "")"
                    let escaped = raw.replacingOccurrences(of: "\"", with: "\"\"")
                    return "\"\(escaped)\""
                }
                lines.append(values.joined(separator: ","))
            }
            return lines.joined(separator: "\n")
        } else if let dict = obj as? [String: Any] {
            var lines = ["key,value"]
            for k in dict.keys.sorted() {
                lines.append("\"\(k)\",\"\(dict[k] ?? "")\"")
            }
            return lines.joined(separator: "\n")
        }
        return "value\n\"\(obj)\""
    }

    private func serializeToTOML(_ obj: Any) -> String {
        if let dict = obj as? [String: Any] {
            return dict.keys.sorted().map { k in
                let v = dict[k]!
                if let s = v as? String { return "\(k) = \"\(s)\"" }
                return "\(k) = \(v)"
            }.joined(separator: "\n")
        }
        return "data = \"\(obj)\""
    }
}

private final class SimpleXMLCollector: NSObject, XMLParserDelegate {
    var result: [String: Any] = [:]
    private var currentKey = ""
    private var currentValue = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        currentKey = elementName
        currentValue = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentValue += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = currentValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            result[elementName] = trimmed
        }
        currentValue = ""
    }
}
