import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Cyber dark theme for Hissn. Colors adapt when the user follows the system
/// appearance; dark is the default and the design target.
enum Theme {
    private static func adaptive(dark: UIColor, light: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: 1.0
        )
    }

    static let background = adaptive(dark: rgb(0x0B0F17), light: rgb(0xF2F5F9))
    static let card = adaptive(dark: rgb(0x141B29), light: rgb(0xFFFFFF))
    static let cardElevated = adaptive(dark: rgb(0x1B2436), light: rgb(0xE8EEF5))
    static let primaryText = adaptive(dark: rgb(0xF1F5F9), light: rgb(0x0B1220))
    static let secondaryText = adaptive(dark: rgb(0x94A3B8), light: rgb(0x526173))
    static let stroke = adaptive(dark: rgb(0x24304A), light: rgb(0xD5DEE9))

    static let emerald = Color(red: 0x10 / 255.0, green: 0xB9 / 255.0, blue: 0x81 / 255.0)
    static let cyan = Color(red: 0x06 / 255.0, green: 0xB6 / 255.0, blue: 0xD4 / 255.0)
    static let danger = Color(red: 0xEF / 255.0, green: 0x44 / 255.0, blue: 0x44 / 255.0)
    static let warning = Color(red: 0xF5 / 255.0, green: 0x9E / 255.0, blue: 0x0B / 255.0)
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

/// Copies a secret to the pasteboard with a 30-second expiration and a visible
/// countdown. Clears the clipboard at zero if it still holds that secret.
final class SecureClipboard: ObservableObject {
    @Published private(set) var secondsRemaining: Int?

    private var timer: Timer?
    private var copiedSecret: String?

    func copy(_ secret: String) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: secret]],
            options: [
                .expirationDate: Date().addingTimeInterval(30),
                .localOnly: true
            ]
        )
        copiedSecret = secret
        secondsRemaining = 30
        Haptics.success()

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, let remaining = self.secondsRemaining else { return }
            if remaining <= 1 {
                self.clearIfNeeded()
            } else {
                self.secondsRemaining = remaining - 1
            }
        }
    }

    func clearIfNeeded() {
        timer?.invalidate()
        timer = nil
        if let secret = copiedSecret, UIPasteboard.general.string == secret {
            UIPasteboard.general.items = []
        }
        copiedSecret = nil
        secondsRemaining = nil
    }
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func hissnCard() -> some View {
        modifier(CardModifier())
    }
}

/// A labelled text input styled for the theme.
struct HissnTextField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""
    var isSecure: Bool = false
    var keyboard: UIKeyboardType = .default

    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
            HStack(spacing: 8) {
                if isSecure && !revealed {
                    SecureField(placeholder, text: $text)
                        .keyboardType(keyboard)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                } else {
                    TextField(placeholder, text: $text)
                        .keyboardType(keyboard)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.never)
                }
                if isSecure {
                    Button {
                        revealed.toggle()
                        Haptics.tap()
                    } label: {
                        Image(systemName: revealed ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(Theme.secondaryText)
                    }
                    .accessibilityLabel(revealed ? "إخفاء" : "إظهار")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
        }
    }
}

/// A labelled multi-line editor styled for the theme.
struct HissnTextEditor: View {
    let title: String
    @Binding var text: String
    var minHeight: CGFloat = 90
    var monospaced: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
            TextEditor(text: $text)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .body)
                .frame(minHeight: minHeight)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(Theme.cardElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
        }
    }
}

struct CopyButton: View {
    let value: String
    var clipboard: SecureClipboard? = nil

    @State private var copied = false

    var body: some View {
        Button {
            if let clipboard = clipboard {
                clipboard.copy(value)
            } else {
                UIPasteboard.general.setItems(
                    [[UTType.utf8PlainText.identifier: value]],
                    options: [
                        .expirationDate: Date().addingTimeInterval(30),
                        .localOnly: true
                    ]
                )
                Haptics.success()
            }
            copied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                copied = false
            }
        } label: {
            Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc.fill")
                .foregroundColor(copied ? Theme.emerald : Theme.cyan)
        }
        .accessibilityLabel("نسخ")
    }
}
