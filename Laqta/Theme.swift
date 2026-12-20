import SwiftUI
import UIKit

enum Theme {
    static let violet = Color(red: 0.49, green: 0.23, blue: 0.93)   // #7C3AED
    static let pink = Color(red: 0.93, green: 0.28, blue: 0.60)     // #EC4899
    static let orange = Color(red: 0.98, green: 0.45, blue: 0.09)   // #F97316
    static let green = Color(red: 0.06, green: 0.73, blue: 0.51)    // #10B981
    static let red = Color(red: 0.94, green: 0.27, blue: 0.27)

    static var brandGradient: LinearGradient {
        LinearGradient(colors: [violet, pink, orange],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var background: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.04, green: 0.04, blue: 0.08, alpha: 1)
                : UIColor(red: 0.97, green: 0.97, blue: 0.99, alpha: 1)
        })
    }

    static var card: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.09, green: 0.09, blue: 0.15, alpha: 1)
                : UIColor.white
        })
    }

    static var cardBorder: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.08)
                : UIColor.black.withAlphaComponent(0.06)
        })
    }

    static var secondaryText: Color { Color.secondary }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

// MARK: - Formatting

enum PriceFormat {
    static func sar(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        formatter.minimumFractionDigits = 0
        formatter.locale = Locale(identifier: "ar_SA")
        let number = formatter.string(from: NSNumber(value: value)) ?? "\(Int(value))"
        return "\(number) ر.س"
    }
}

// MARK: - Shared components

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.cardBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func laqtaCard() -> some View { modifier(CardModifier()) }
}

struct StoreBadge: View {
    let store: Store
    var body: some View {
        Text(store.arabicName)
            .font(.caption2.weight(.bold))
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(store.brandColor, in: Capsule())
    }
}

struct TagChip: View {
    let text: String
    var icon: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.caption2)
            }
            Text(text).font(.caption.weight(.medium))
        }
        .foregroundColor(Theme.violet)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Theme.violet.opacity(0.12), in: Capsule())
    }
}

struct StarsView: View {
    let rating: Double
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in
                Image(systemName: Double(index) <= rating.rounded() ? "star.fill" : "star")
                    .font(.caption2)
                    .foregroundColor(.orange)
            }
            Text(String(format: "%.1f", rating))
                .font(.caption2.weight(.semibold))
                .foregroundColor(Theme.secondaryText)
        }
    }
}

struct ProductThumbnail: View {
    let urlString: String?
    var size: CGFloat = 84

    var body: some View {
        Group {
            if let urlString, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        placeholder
                    default:
                        ZStack {
                            Theme.violet.opacity(0.08)
                            ProgressView()
                        }
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            Theme.brandGradient.opacity(0.85)
            Image(systemName: "camera.viewfinder")
                .font(.title2)
                .foregroundColor(.white.opacity(0.9))
        }
    }
}

/// Skeleton placeholder with a moving shimmer, shown while searching.
struct SkeletonCard: View {
    @State private var phase: CGFloat = -1

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 14)
                .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 6).frame(height: 14)
                RoundedRectangle(cornerRadius: 6).frame(width: 140, height: 14)
                RoundedRectangle(cornerRadius: 6).frame(width: 90, height: 18)
            }
            Spacer()
        }
        .padding(14)
        .foregroundColor(Color.gray.opacity(0.25))
        .laqtaCard()
        .overlay(
            GeometryReader { geo in
                LinearGradient(colors: [.clear, Color.white.opacity(0.35), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: geo.size.width * 0.6)
                    .offset(x: phase * geo.size.width)
                    .blendMode(.overlay)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        )
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                phase = 1.6
            }
        }
    }
}

struct DemoBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "sparkles")
            Text("وضع تجريبي")
        }
        .font(.caption.weight(.bold))
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Theme.brandGradient, in: Capsule())
    }
}
