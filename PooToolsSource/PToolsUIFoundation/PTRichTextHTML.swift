// English: HTML is converted through one UIKit-owned entry point. Sanitizing
// and plain-text recovery are Foundation-only operations and never invoke the
// UIKit importer off the main actor.
// 中文：HTML 统一从 UIKit 所有的入口转换；清理和纯文本降级只使用 Foundation，
// 不会在主线程之外调用 UIKit importer。

import Foundation
import UIKit

public enum PTRichTextHTMLImportState: String, Sendable {
    case success
    case empty
    case fallback
    case failed
    case cancelled
}

public struct PTRichTextHTMLImportResult: Sendable {
    public let richText: PTRichText
    public let state: PTRichTextHTMLImportState
    public let errorDescription: String?

    public init(richText: PTRichText,
                state: PTRichTextHTMLImportState,
                errorDescription: String? = nil) {
        self.richText = richText
        self.state = state
        self.errorDescription = errorDescription
    }
}

@MainActor
public struct PTRichTextHTMLImportOptions {
    public var defaultFont: UIFont?
    public var defaultTextColor: UIColor?
    public var themeIdentifier: String
    public var locale: Locale
    public var allowsExternalResources: Bool

    public init(defaultFont: UIFont? = nil,
                defaultTextColor: UIColor? = nil,
                themeIdentifier: String = "default",
                locale: Locale = .current,
                allowsExternalResources: Bool = false) {
        self.defaultFont = defaultFont
        self.defaultTextColor = defaultTextColor
        self.themeIdentifier = themeIdentifier
        self.locale = locale
        self.allowsExternalResources = allowsExternalResources
    }
}

// This parser intentionally does not create NSAttributedString. It is used
// for safe fallback and can be called from a detached task in future hosts.
public enum PTRichTextHTMLParser {
    public static func plainText(from html: String) -> String {
        guard !html.isEmpty else { return "" }
        var value = html
        value = replacing(value, pattern: "(?is)<!--.*?-->|<script\\b[^>]*>.*?</script>|<style\\b[^>]*>.*?</style>", with: "")
        value = replacing(value, pattern: "(?i)<\\s*(br|/p|/div|/li|/h[1-6])\\s*/?>", with: "\n")
        value = replacing(value, pattern: "(?s)<[^>]+>", with: "")
        value = decodeEntities(value)
        let lines = value.split(whereSeparator: { $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func contentHash(_ value: String) -> String {
        var hash: UInt64 = 14695981039346656037
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return String(format: "%016llx", hash)
    }

    fileprivate static func sanitized(_ html: String,
                                      allowsExternalResources: Bool) -> String {
        guard !allowsExternalResources else { return html }
        var value = replacing(html,
                              pattern: "(?is)<!--.*?-->|<script\\b[^>]*>.*?</script>|<style\\b[^>]*>.*?</style>",
                              with: "")
        value = replacing(value,
                          pattern: "(?is)<(img|video|audio|source|iframe|object|embed)\\b[^>]*>",
                          with: "")
        value = replacing(value,
                          pattern: "(?i)\\s(?:src|srcset|poster|background)\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)",
                          with: "")
        value = replacing(value, pattern: "(?i)url\\s*\\([^)]*\\)", with: "")
        return value
    }

    private static func replacing(_ value: String,
                                  pattern: String,
                                  with replacement: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return value }
        return expression.stringByReplacingMatches(in: value,
                                                   options: [],
                                                   range: NSRange(location: 0, length: (value as NSString).length),
                                                   withTemplate: replacement)
    }

    private static func decodeEntities(_ value: String) -> String {
        var result = value
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
                        "&quot;": "\"", "&#39;": "'", "&apos;": "'"]
        entities.forEach { result = result.replacingOccurrences(of: $0.key, with: $0.value) }
        guard let expression = try? NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|[0-9]+);?") else { return result }
        let matches = expression.matches(in: result,
                                         range: NSRange(location: 0, length: (result as NSString).length))
        for match in matches.reversed() {
            let raw = (result as NSString).substring(with: match.range(at: 1))
            let radix = raw.lowercased().hasPrefix("x") ? 16 : 10
            let digits = raw.dropFirst(radix == 16 ? 1 : 0)
            guard let scalar = UInt32(digits, radix: radix),
                  let unicode = UnicodeScalar(scalar) else { continue }
            result = (result as NSString).replacingCharacters(in: match.range,
                                                               with: String(unicode))
        }
        return result
    }
}

@MainActor
public enum PTRichTextHTMLImporter {
    public static func convert(_ html: String,
                               options: PTRichTextHTMLImportOptions = .init()) async -> PTRichTextHTMLImportResult {
        guard !Task.isCancelled else {
            return PTRichTextHTMLImportResult(richText: PTRichText(""), state: .cancelled)
        }
        let fallbackText = PTRichTextHTMLParser.plainText(from: html)
        guard !fallbackText.isEmpty else {
            return PTRichTextHTMLImportResult(richText: PTRichText(""), state: .empty)
        }

        let safeHTML = PTRichTextHTMLParser.sanitized(html,
                                                       allowsExternalResources: options.allowsExternalResources)
        let font = options.defaultFont ?? UIFont.systemFont(ofSize: UIFont.systemFontSize)
        let context = PTRichTextRenderContext(font: font,
                                               themeIdentifier: options.themeIdentifier,
                                               locale: options.locale)
        let key = PTRichTextCacheKey(contentHash: PTRichTextHTMLParser.contentHash(safeHTML),
                                     context: context,
                                     kind: "html")
        if let cached = PTRichTextCache.shared.value(for: key) {
            return PTRichTextHTMLImportResult(richText: PTRichText(cached), state: .success)
        }

        do {
            var imported = try NSAttributedString(data: Data(safeHTML.utf8),
                                                   options: [
                                                       .documentType: NSAttributedString.DocumentType.html,
                                                       .characterEncoding: String.Encoding.utf8.rawValue
                                                   ],
                                                   documentAttributes: nil)
            if imported.length > 0 {
                let mutable = NSMutableAttributedString(attributedString: imported)
                let range = NSRange(location: 0, length: mutable.length)
                mutable.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                    if value == nil { mutable.addAttribute(.font, value: font, range: subrange) }
                }
                if let color = options.defaultTextColor {
                    mutable.enumerateAttribute(.foregroundColor, in: range, options: []) { value, subrange, _ in
                        if value == nil { mutable.addAttribute(.foregroundColor, value: color, range: subrange) }
                    }
                }
                imported = mutable
                PTRichTextCache.shared.insert(imported, for: key, cost: max(1, imported.length * 4))
                return PTRichTextHTMLImportResult(richText: PTRichText(imported), state: .success)
            }
        } catch {
            // The parser below is the explicit, content-preserving fallback.
            return PTRichTextHTMLImportResult(richText: PTRichText(fallbackText),
                                              state: .fallback,
                                              errorDescription: String(describing: error))
        }

        return PTRichTextHTMLImportResult(richText: PTRichText(fallbackText), state: .fallback)
    }
}

@MainActor
public final class PTRichTextHTMLLoadToken {
    private var task: Task<Void, Never>?

    fileprivate init(task: Task<Void, Never>) {
        self.task = task
    }

    public func cancel() {
        task?.cancel()
        task = nil
    }

    deinit { task?.cancel() }
}

@MainActor
public final class PTRichTextHTMLLoader {
    private var generation: UInt64 = 0
    private var activeTask: Task<Void, Never>?

    public init() {}

    @discardableResult
    public func load(_ html: String,
                     options: PTRichTextHTMLImportOptions = .init(),
                     completion: @escaping @MainActor @Sendable (PTRichTextHTMLImportResult) -> Void) -> PTRichTextHTMLLoadToken {
        generation &+= 1
        let currentGeneration = generation
        activeTask?.cancel()
        let task = Task { @MainActor [weak self] in
            await Task.yield()
            let result = await PTRichTextHTMLImporter.convert(html, options: options)
            guard let self, self.generation == currentGeneration else { return }
            completion(result)
        }
        activeTask = task
        return PTRichTextHTMLLoadToken(task: task)
    }

    public func cancel() {
        generation &+= 1
        activeTask?.cancel()
        activeTask = nil
    }
}

@MainActor
public extension PTRichText {
    static func fromHTML(_ html: String,
                         options: PTRichTextHTMLImportOptions = .init()) async -> PTRichTextHTMLImportResult {
        await PTRichTextHTMLImporter.convert(html, options: options)
    }
}
