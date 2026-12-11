import SwiftUI

struct FolderSetupView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.icloud")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Choose a Database Folder")
                .font(.title2)
            Text("HomeLog stores its data as a single file in a folder you choose. Pick a folder inside iCloud Drive or Dropbox to use HomeLog from more than one Mac — just not at the same time.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 360)
            Button("Choose Folder…") {
                appModel.chooseFolder()
            }
            .buttonStyle(.borderedProminent)
            .pointerCursor()
        }
        .frame(minWidth: 480, minHeight: 320)
        .padding()
    }
}
