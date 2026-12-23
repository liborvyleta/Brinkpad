import SwiftUI

struct AboutPane: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text(verbatim: "Brinkpad").font(.system(size: 26, weight: .bold))
            Text("Version \(AppInfo.version)").foregroundStyle(.secondary)
            Text("Brinkpad collects nothing. It only goes online to look for a new version.")
                .padding(.top, 8)
            HStack {
                Link("Source Code", destination: AppInfo.website)
                Link("Report a Problem", destination: AppInfo.website.appending(path: "issues"))
            }
            .buttonStyle(.bordered)
            .padding(.top, 8)
            HStack(spacing: 4) {
                Text(verbatim: "© 2026")
                Link(destination: AppInfo.author) { Text(verbatim: "Libor Výleta") }
                Text(verbatim: "· MIT License")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum AppInfo {
    static let website = URL(string: "https://github.com/liborvyleta/Brinkpad")!
    static let author = URL(string: "https://www.linkedin.com/in/libor-vyleta/")!
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
