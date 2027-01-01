import DockerCore
import SwiftUI

@main
struct DinghyApp: App {
    private let buildInfo = Bundle.main.infoDictionary.flatMap(BuildInfo.init)

    var body: some Scene {
        WindowGroup {
            WelcomeView(buildInfo: buildInfo)
        }
    }
}
