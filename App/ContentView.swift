import SwiftUI
import HomeLogCore

struct ContentView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        Group {
            switch appModel.state {
            case .needsFolder:
                FolderSetupView()
            case .opening:
                ProgressView("Opening database…")
                    .frame(minWidth: 480, minHeight: 320)
            case .ready:
                MainShellView()
            case .failed(let message):
                FailureView(message: message)
            }
        }
    }
}

private struct FailureView: View {
    @Environment(AppModel.self) private var appModel
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32))
                .foregroundStyle(.orange)
            Text(message)
                .multilineTextAlignment(.center)
            HStack {
                Button("Choose a Different Folder") {
                    appModel.chooseDifferentFolder()
                }
                .pointerCursor()
                Button("Try Again") {
                    appModel.retryOpen()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .pointerCursor()
            }
        }
        .frame(minWidth: 480, minHeight: 320)
        .padding()
    }
}
