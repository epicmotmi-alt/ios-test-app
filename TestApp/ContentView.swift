import SwiftUI

struct ContentView: View {
    @State private var counter = 0

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.02, green: 0.23, blue: 0.18),
                         Color(red: 0.05, green: 0.55, blue: 0.42)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 84))
                    .foregroundStyle(.white)

                VStack(spacing: 8) {
                    Text("نجحت التجربة")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)

                    Text("هذا التطبيق انبنى عبر GitHub Actions\nووصل لجهازك بشهادتك")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.85))
                }

                Button {
                    counter += 1
                } label: {
                    Text(counter == 0 ? "جرّبني" : "ضغطتني \(counter) مرة")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.02, green: 0.30, blue: 0.24))
                        .padding(.horizontal, 32)
                        .padding(.vertical, 14)
                        .background(.white, in: Capsule())
                }

                Text("الإصدار 1.0")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(32)
        }
    }
}

#Preview {
    ContentView()
}
