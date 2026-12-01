import SwiftUI

/// "Administrator privileges are required for this file" (concept §12.5): shown once per drop that added
/// files only root can read, with a button that opens Settings, where Privileges approves them.
struct RootApprovalBanner: View {
    let files: [URL]

    @Environment(EditorModel.self) private var editor
    @Environment(\.openSettings) private var openSettings

    /// Names listed by name; more are summarized as "n more".
    private static let listedNameCount = 3

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            Image(systemName: "lock.fill")
                .foregroundStyle(.orange)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.extraSmall) {
                Text("Administrator approval needed", bundle: .module)
                    .fontWeight(.medium)
                Text(filesSentence)
                    .font(.callout)
                Text(
                    "Approve once in Settings → Privileges. Until then, macselect cannot back up files that only root can read.",
                    bundle: .module
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button {
                        openSettings()
                    } label: {
                        Text("Open Settings…", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .help(Text("Opens Settings; approve the files under Privileges", bundle: .module))
                    Button {
                        editor.dismissRootFileNotice()
                    } label: {
                        Text("OK", bundle: .module)
                    }
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.medium)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .padding([.horizontal, .top], Spacing.small)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Administrator approval needed", bundle: .module))
    }

    /// "“hosts” can only be read with administrator rights." or the list form for several files.
    private var filesSentence: String {
        let names = files.map { "“\($0.lastPathComponent)”" }
        if names.count == 1, let name = names.first {
            return String(
                localized: LocalizedStringResource(
                    "\(name) can only be read with administrator rights.",
                    bundle: .macselectUI))
        }
        var listed = Array(names.prefix(Self.listedNameCount))
        let remaining = names.count - listed.count
        if remaining > 0 {
            listed.append(String(localized: LocalizedStringResource("\(remaining) more", bundle: .macselectUI)))
        }
        let list = listed.formatted(.list(type: .and))
        return String(
            localized: LocalizedStringResource(
                "These files can only be read with administrator rights: \(list).",
                bundle: .macselectUI))
    }
}

#Preview("One file") {
    RootApprovalBanner(files: [URL(filePath: "/etc/hosts")])
        .targetPreviewEnvironment(.targetPreview())
        .frame(width: 420)
}

#Preview("Several files, dark") {
    RootApprovalBanner(
        files: ["/etc/hosts", "/etc/sudoers", "/private/etc/ssh/sshd_config", "/Library/Keychains/System.keychain"]
            .map { URL(filePath: $0) }
    )
    .targetPreviewEnvironment(.targetPreview())
    .frame(width: 420)
    .preferredColorScheme(.dark)
}
