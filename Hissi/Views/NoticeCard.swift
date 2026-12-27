import SwiftUI

// A block's answer when it has nothing to list — "no station nearby", "no
// recent searches": a symbol and one sentence on the row surface, so it
// reads as a result rather than as a footnote. One VoiceOver element.
//
// With an action (the notice of the alerts sheet, FR29) the text is one
// element and the button a second one below it, so VoiceOver reads the
// notice first and then offers the button.
struct NoticeCard: View {
    struct Action {
        let title: LocalizedStringKey
        let perform: () -> Void
    }

    private let text: Text
    private let systemImage: String
    private let action: Action?

    init(text: LocalizedStringKey, systemImage: String) {
        self.text = Text(text)
        self.systemImage = systemImage
        self.action = nil
    }

    // For text that is already localized (BackgroundUpdateNotice in Shared/).
    init(verbatim text: String, systemImage: String, action: Action? = nil) {
        self.text = Text(verbatim: text)
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                text
            } icon: {
                Image(systemName: systemImage)
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let action {
                Button(action.title, action: action.perform)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.hissiSurface, in: RoundedRectangle(cornerRadius: 12))
    }
}
