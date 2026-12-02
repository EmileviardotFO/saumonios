import SwiftUI
import Translation

/// Translates news titles that are not in English, on the phone (Apple Translation, iOS 18+).
/// Nothing leaves the device; the first time, iOS may ask to download the languages.
struct NewsTranslation: ViewModifier {
    let items: [Outlook.NewsItem]
    @Binding var translated: [String: String]

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.modifier(NewsTranslator18(items: items, translated: $translated))
        } else {
            content
        }
    }
}

@available(iOS 18.0, *)
struct NewsTranslator18: ViewModifier {
    let items: [Outlook.NewsItem]
    @Binding var translated: [String: String]
    @State var queue: [String] = []
    @State var current: String? = nil
    @State var config: TranslationSession.Configuration? = nil

    func body(content: Content) -> some View {
        content
            .task(id: items.count) {
                queue = Array(Set(items.compactMap { $0.lang }.filter { $0 != "en" })).sorted()
                next()
            }
            .translationTask(config) { session in
                let lang = current
                let requests = items.filter { $0.lang == lang && translated[$0.url] == nil }
                    .map { TranslationSession.Request(sourceText: $0.title, clientIdentifier: $0.url) }
                if !requests.isEmpty, let responses = try? await session.translations(from: requests) {
                    for r in responses {
                        if let id = r.clientIdentifier { translated[id] = r.targetText }
                    }
                }
                next()
            }
    }

    private func next() {
        guard !queue.isEmpty else {
            config = nil
            current = nil
            return
        }
        let lang = queue.removeFirst()
        current = lang
        let code = lang == "no" ? "nb" : lang
        config = TranslationSession.Configuration(source: Locale.Language(identifier: code),
                                                  target: Locale.Language(identifier: "en"))
    }
}
