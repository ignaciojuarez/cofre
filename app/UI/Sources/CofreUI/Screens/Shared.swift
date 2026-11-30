#if canImport(UIKit)
    import SwiftUI
    import UniformTypeIdentifiers

    // Small pieces several panes share. Panes are written once and used on every width.

    /// Check / spinner / pending / cross for a stage or step.
    struct StatusMark: View {
        let state: CheckState
        var body: some View {
            switch state {
            case .ready: PixelIcon(.check, size: 14)
            case .checking: Spinner()
            case .failed, .blocked: PixelIcon(.cross, size: 12)
            case .unknown: PendingMark()
            }
        }
    }

    /// Account chip for column headers.
    struct AccountChip: View {
        @Environment(CofreStore.self) private var store
        @Environment(NavModel.self) private var nav
        var body: some View {
            if let a = store.activeAccount {
                Button {
                    nav.section = .settings
                    nav.settingsPane = .accounts
                } label: {
                    HStack(spacing: 8) {
                        PixelIcon(.head, size: 22)
                        Text(verbatim: a.name).cofreFont(.buttonS).foregroundStyle(Color.cofre.ink).lineLimit(1)
                    }
                    .padding(.leading, 3).padding(.trailing, 10).padding(.vertical, 3)
                    .block(.button)
                    .contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(.plain)
                .blockPointer()
                .blockFocusRing()
                .accessibilityLabel(Text("Account \(a.name)"))
            }
        }
    }

    extension CheckState {
        var tone: Tone {
            switch self {
            case .ready: .success
            case .failed, .blocked: .danger
            case .checking: .accent
            case .unknown: .neutral
            }
        }
    }

    extension InstanceSummary {
        var sizeLine: String {
            [modCount.map { "\($0) mods" }, Fmt.bytes(sizeBytes)].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// Starts a launch and shows the takeover.
    @MainActor func startLaunch(_ store: CofreStore, _ nav: NavModel, instanceID: String? = nil, rejoin: RejoinIntent? = nil) {
        store.play(instanceID, rejoin: rejoin)
        if store.pendingModCompatibility == nil { nav.showingLaunch = true }
    }

    /// Installed content rows with a switch (M04, instance detail).
    struct InstalledRows: View {
        let items: [InstalledItem]
        /// The list's compatibility check, worked out once for all its rows.
        let compat: CompatibilityContext?
        var onRemove: (InstalledItem) -> Void = { _ in }
        var onOpenLocal: (InstalledItem) -> Void = { _ in }
        @Environment(CofreStore.self) private var store
        @Environment(NavModel.self) private var nav
        var body: some View {
            ForEach(items) { item in
                VStack(spacing: 6) {
                    ZStack(alignment: .trailing) {
                        Button { open(item) } label: {
                            // Reserve the switch's slot in the shared row. The real Toggle is a sibling so its
                            // block control is independent from the row button.
                            ModRow(
                                title: item.name, subtitle: subtitle(item), icon: icon(item),
                                isSelected: nav.mod == .project(item.projectID ?? ""), badges: badges(item)
                            ) { Color.clear.frame(width: 44, height: 44) }
                        }
                        .buttonStyle(RowButtonStyle())
                        Toggle(isOn: Binding(get: { item.enabled }, set: { store.setEnabled($0, item: item) })) {
                            EmptyView()
                        }
                        .toggleStyle(.block)
                        .frame(width: 44, height: 44)
                        .padding(.trailing, 11)
                        .accessibilityLabel(Text("\(item.name), \(item.enabled ? "on" : "off")"))
                    }
                    // Outside the toggle: its whole row is one button.
                    if item.enabled, let need = item.needs.first { needs(need) }
                }
                .opacity(item.enabled ? 1 : 0.6)
                .contextMenu {
                    Button(item.enabled ? "Turn off" : "Turn on") { store.setEnabled(!item.enabled, item: item) }
                    if item.updateTo != nil {
                        Button("Update") {
                            store.ensureProjectSummary(for: item)
                            if let project = store.projectSummary(for: item) { store.update(project) }
                        }
                    }
                    Button("Delete", role: .destructive) { onRemove(item) }
                }
            }
        }
        private func open(_ item: InstalledItem) {
            guard item.kind == .mods else { return }
            if let id = item.projectID {
                store.ensureProjectSummary(for: item)
                nav.mod = .project(id)
            } else {
                onOpenLocal(item)
            }
        }
        private func icon(_ item: InstalledItem) -> ModIconSource {
            if let url = item.iconURL { return .remote(url) }
            if let data = item.iconPNG { return .local(data, key: item.iconCacheKey ?? item.id) }
            return .placeholder()
        }
        private func subtitle(_ item: InstalledItem) -> String {
            guard item.enabled else { return String(localized: "Off") }
            let version = VersionLabel.clean(item.version)
            return [version, item.loader].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
        private func badges(_ item: InstalledItem) -> [ModBadge] {
            var out: [ModBadge] = []
            if let issue = compat?.issue(for: item) { out.append(ModBadge(issue.badge, tone: .warn)) }
            if item.updateTo != nil { out.append(ModBadge("Update", tone: .warn)) }
            if item.kind != .mods && item.inUse { out.append(ModBadge("In use", tone: .success)) }
            return out
        }
        /// "Needs Kotlin for Forge · Get": the jar declares it, Modrinth didn't, and the game won't load without it.
        private func needs(_ need: ProjectDependency) -> some View {
            HStack(spacing: 8) {
                Badge("Needs \(need.name)", tone: .warn)
                Spacer(minLength: 4)
                BlockButton(
                    "Get", role: .primary, size: .small, fullWidth: false,
                    isLoading: store.modInstalls[need.id].map { !$0.isFinished } ?? false
                ) { store.get(need.id, kind: .mods) }
            }
        }
    }

    /// The system share sheet for a file, from anywhere (menus can't host a `ShareLink`).
    @MainActor func presentShareSheet(_ url: URL) {
        guard
            let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: {
                $0.activationState == .foregroundActive
            }),
            var top = scene.keyWindow?.rootViewController
        else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(
            x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        top.present(sheet, animated: true)
    }

    extension Confirmation {
        var title: Text {
            switch self {
            case .deleteInstance(let i): Text("Delete \(i.name)?")
            case .removeAccount(let a): Text("Remove \(a.name)?")
            case .removeServer(let s): Text("Delete \(s.name)?")
            }
        }
        var message: Text {
            switch self {
            case .deleteInstance: Text("Worlds and mods in its folder are removed too.")
            case .removeAccount: Text("You can sign in again any time.")
            case .removeServer: Text("It's gone from this instance's list in game too. Other instances keep theirs.")
            }
        }
        var actionTitle: LocalizedStringKey {
            switch self {
            case .deleteInstance: "Delete instance"
            case .removeAccount: "Remove"
            case .removeServer: "Delete"
            }
        }
    }

    /// Reads a picked file with security scope.
    func readPicked(_ result: Result<[URL], Error>) -> (URL, Data)? {
        guard case .success(let urls) = result, let url = urls.first else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return (try? Data(contentsOf: url)).map { (url, $0) }
    }

    extension UTType {
        static let mrpack = UTType(filenameExtension: "mrpack") ?? .zip
        static let jar = UTType(filenameExtension: "jar") ?? .data
        /// Fallback files from the Mac command are `<device name>.mobiledevicepairing`. A plain `.plist` still works.
        static let pairingFile = UTType(filenameExtension: "mobiledevicepairing", conformingTo: .data) ?? .data
        static let pairingFiles: [UTType] = [.pairingFile, .propertyList, .xmlPropertyList]
    }

    /// Getting the pairing key: one command on a Mac with this device plugged in. The key arrives over the cable,
    /// so this rechecks setup while it's on screen. Shared by Setup S04 and Settings X04; show it only while pairing
    /// isn't ready. Three steps with the command where it's used, then the key-file fallback.
    struct PairingGuide: View {
        @Environment(CofreStore.self) private var store
        @State private var copied = false

        var body: some View {
            VStack(spacing: 8) {
                step(1, "Plug this \(device) into a Mac")
                VStack(spacing: 12) {
                    CableArt()
                    HStack(spacing: 8) {
                        Spinner(size: 12)
                        Text("Waiting for your key…").cofreFont(.secondary).foregroundStyle(Color.cofre.inkSoft)
                    }
                }
                .padding(.vertical, 16).frame(maxWidth: .infinity).block(.well)
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(3))
                        await store.backend.recheckSetup()
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    stepTitle(2, "On your Mac, open the Terminal app and run this")
                    Text(verbatim: CofreLinks.pairCommand).cofreFont(.code).foregroundStyle(Color.cofre.ink)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading).block(.well)
                    HStack(spacing: 8) {
                        BlockButton(copied ? "Copied" : "Copy", icon: copied ? .check : .paper, role: .primary) {
                            UIPasteboard.general.string = CofreLinks.pairCommand
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            copied = true
                            Task {
                                try? await Task.sleep(for: .seconds(2))
                                copied = false
                            }
                        }
                        ShareLink(item: CofreLinks.pairCommand) { Text("Share") }.buttonStyle(.block(.secondary))
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).block(.panel)
                step(3, "Tap Trust on this \(device)")
            }
            KeyFileCard()
        }

        /// "iPhone" or "iPad". Product names, so not localized.
        private var device: String { UIDevice.current.model }

        private func step(_ n: Int, _ title: LocalizedStringKey) -> some View {
            stepTitle(n, title).padding(12).frame(maxWidth: .infinity, alignment: .leading).block(.panel)
        }

        private func stepTitle(_ n: Int, _ title: LocalizedStringKey) -> some View {
            HStack(spacing: 10) {
                RowIndex(n)
                Text(title).cofreFont(.rowTitle).foregroundStyle(Color.cofre.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// "I have a key file": the `.mobiledevicepairing` file the Mac command saves when it can't place the key over
    /// the cable. Says never to share it, since it's a key to the iPhone.
    struct KeyFileCard: View {
        var title: LocalizedStringKey = "I have a key file"
        @Environment(CofreStore.self) private var store
        @State private var choosing = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    choosing = true
                } label: {
                    HStack(spacing: 12) {
                        PixelIcon(.paper, size: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).cofreFont(.rowTitle).foregroundStyle(Color.cofre.ink)
                            Text("The .mobiledevicepairing file the Mac made").cofreFont(.secondary)
                                .foregroundStyle(Color.cofre.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Chevron()
                    }
                    .padding(12).frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle()).block(.panel)
                }
                .buttonStyle(.plain)
                HStack(spacing: 6) {
                    PixelIcon(.shield, size: 12)
                    Text("Never share this file. It's a key to your iPhone.").cofreFont(.secondary)
                        .foregroundStyle(Color.cofre.muted).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: UTType.pairingFiles + [.data]) { r in
                if let (_, data) = readPicked(r.map { [$0] }) { store.importPairing(data) }
            }
        }
    }

    /// A Mac and an iPhone joined by a cable, with a dot running from Mac to iPhone: the key on its way.
    /// Still when Reduce Motion is on.
    struct CableArt: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        private static let rows = [
            "..kkkkkkkkkkkkkkkkkkkk..............kkkkkkkkk",
            "..kssssssssssssssssssk..............ksskkkssk",
            "..kssssssssssssssssssk..............ksssssssk",
            "..ksswswwwwwwwwwwssssk..............ksssssssk",
            "..kssssssssssssssssssk..............ksYYssssk",
            "..ksswswwwwwsGsssssssk..............kYssYYYYk",
            "..kssssssssssssssssssk..............ksYYssYsk",
            "..kssssssssssssssssssk..............ksssssssk",
            "..kssssssssssssssssssk..............ksssssssk",
            "..kssssssssssssssssssk..............kswwwwwsk",
            "..kssssssssssssssssssk..............ksssssssk",
            "..kkkkkkkkkkkkkkkkkkkk..............ksssssssk",
            "ggggggggggggggggggggggggcccc........kkkkkkkkk",
            ".kkkkkkkkkkkkkkkkkkkkkk....c............c....",
            "...........................cccccccccccccc....",
        ]
        /// The cable, from the Mac's side to the iPhone's port.
        private static let cable: [(x: Int, y: Int)] =
            (24...27).map { ($0, 12) } + [(27, 13)] + (27...40).map { ($0, 14) } + [(40, 13)]

        var body: some View {
            TimelineView(.periodic(from: .now, by: 0.12)) { context in
                let tick = reduceMotion ? -1 : Int(context.date.timeIntervalSinceReferenceDate / 0.12)
                PixelArt(frame(dot: tick < 0 ? nil : tick % (Self.cable.count + 6)), palette: palette, pixel: 5)
            }
            .accessibilityElement()
            .accessibilityLabel(Text("A Mac connected to this iPhone with a cable"))
        }

        private func frame(dot: Int?) -> [String] {
            guard let dot, dot < Self.cable.count else { return Self.rows }
            var rows = Self.rows.map(Array.init)
            let p = Self.cable[dot]
            rows[p.y][p.x] = "D"
            return rows.map { String($0) }
        }

        private var palette: [Character: Color] {
            [
                "k": Color.cofre.muted, "s": Color.cofre.panel, "w": Color.cofre.accent, "g": Color.cofre.inkSoft,
                "c": Color.cofre.inkSoft, "Y": Color.cofre.warn, "G": Color.cofre.success, "D": Color.cofre.warn,
            ]
        }
    }
#endif

#if canImport(UIKit)
struct ReportPreviewSheet: View {
    let preview: ReportPreviewData
    let url: URL
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            SheetHeader("Share report")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("Hidden before it leaves")
                    Text("Personal names, account IDs, tokens, server addresses and file paths are redacted.")
                        .cofreFont(.secondary).foregroundStyle(Color.cofre.inkSoft)
                    ListSection("Report fields", spacing: 4) {
                        ForEach(preview.fields, id: \.self) { Text(verbatim: $0).cofreFont(.code).foregroundStyle(Color.cofre.inkSoft).padding(.horizontal, 10).padding(.vertical, 7) }
                    }
                    ListSection("Files in report.zip", spacing: 4) {
                        ForEach(preview.files, id: \.self) { Text(verbatim: $0).cofreFont(.code).foregroundStyle(Color.cofre.inkSoft).padding(.horizontal, 10).padding(.vertical, 7) }
                    }
                }.padding(16)
            }
            HStack(spacing: 8) {
                BlockButton("Cancel") { dismiss() }
                BlockButton("Share report", icon: .paper, role: .primary) { dismiss(); presentShareSheet(url) }
            }.padding(16)
        }
    }
}
#endif
