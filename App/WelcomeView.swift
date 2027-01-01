import DockerCore
import SwiftUI

struct WelcomeView: View {
    let buildInfo: BuildInfo?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image("DinghyMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)

                Text("Dinghy")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)

                Text("Early development")
                    .foregroundStyle(.secondary)

                if let buildInfo {
                    Text("Version \(buildInfo.version) (\(buildInfo.build))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
    }
}

#Preview {
    WelcomeView(buildInfo: nil)
}
