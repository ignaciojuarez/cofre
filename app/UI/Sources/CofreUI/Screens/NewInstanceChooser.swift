#if canImport(UIKit)
    import CofreKit
    import SwiftUI

    // P04 New instance: the three ready-made instances first, each with what it can and can't do; a preview with its
    // mods; Custom opens the full form. From Mods or a server (a plan), the sheet opens on the form.

    public struct NewInstanceSheet: View {
        enum Page: Hashable {
            case chooser
            case preset(CofrePreset)
            case custom
        }

        @Environment(CofreStore.self) private var store
        @Environment(NavModel.self) private var nav
        @Environment(\.dismiss) private var dismiss
        @State private var page: Page
        private let plan: NewInstancePlan?

        public init(plan: NewInstancePlan? = nil) {
            self.init(plan: plan, page: plan == nil ? .chooser : .custom)
        }

        init(plan: NewInstancePlan?, page: Page) {
            self.plan = plan
            _page = State(initialValue: page)
        }

        public var body: some View {
            Group {
                switch page {
                case .chooser:
                    PresetChooser(open: { go(.preset($0)) }, custom: { go(.custom) })
                case .preset(let preset):
                    PresetPreview(preset: preset, back: { go(.chooser) }, finish: finish)
                case .custom:
                    CustomInstanceForm(plan: plan, back: plan == nil ? { go(.chooser) } : nil, finish: finish)
                }
            }
            .onDisappear {
                store.newInstancePlan = nil
                store.lastError = nil
            }
        }

        private func go(_ next: Page) {
            store.lastError = nil
            page = next
        }

        private func finish(_ made: InstanceSummary) async {
            dismiss()
            if let plan {
                // From Mods: stay there, on the new instance. From a server that needs this version: save it
                // there and show Servers, one tap from Join.
                if let server = plan.server {
                    await store.addServer(address: server.address, name: server.name, from: server, to: made.id)
                }
                await store.selectInstance(made.id)
                if plan.server != nil { nav.playPane = 2 }
            } else {
                nav.instance = made.id
                nav.section = .instances
            }
        }
    }

    // MARK: What a preset can do

    /// One capability line, always stated both ways, so a card also says what it can't do.
    struct PresetFeature: Identifiable, Equatable {
        enum State: Equatable { case yes, no, experimental }
        let id: String
        let symbol: String
        let title: String
        let detail: String
        let state: State

        static func list(for preset: CofrePreset) -> [PresetFeature] {
            let c = preset.capabilities
            let metal = c.renderer == "metal"
            return [
                c.smartTouch
                    ? .init(
                        id: "touch", symbol: "hand.tap", title: String(localized: "Smart touch"),
                        detail: String(
                            localized:
                                "Tap a mob to hit it, tap a block to use it, hold to break. Buttons change with what you aim at."
                        ), state: .yes)
                    : .init(
                        id: "touch", symbol: "hand.point.up", title: String(localized: "Basic touch only"),
                        detail: String(
                            localized:
                                "Tap is a right click and hold a left click, at the crosshair. No tap-to-hit or context buttons."
                        ), state: .no),
                c.controller
                    ? .init(
                        id: "controller", symbol: "gamecontroller", title: String(localized: "Controller"),
                        detail: String(
                            localized: "Pair a game controller and play. Touch controls hide while you use it."),
                        state: .yes)
                    : .init(
                        id: "controller", symbol: "gamecontroller", title: String(localized: "No controller"),
                        detail: String(localized: "Game controllers don't work in this instance."), state: .no),
                c.shaders
                    ? .init(
                        id: "shaders", symbol: "sparkles", title: String(localized: "Shaders (Iris)"),
                        detail: String(
                            localized:
                                "Iris loads shader packs for light and shadows. Experimental: not tested on a device yet."
                        ),
                        state: .experimental)
                    : .init(
                        id: "shaders", symbol: "sparkles", title: String(localized: "No shaders"),
                        detail: String(localized: "Shader packs need Iris, which this instance doesn't include."),
                        state: .no),
                c.modCount > 0
                    ? .init(
                        id: "mods", symbol: "puzzlepiece.extension", title: String(localized: "\(c.modCount) mods"),
                        detail: String(localized: "Installed for you, at versions tested together."), state: .yes)
                    : .init(
                        id: "mods", symbol: "puzzlepiece.extension", title: String(localized: "No mods"),
                        detail: String(localized: "Minecraft as Mojang ships it. Add mods later from Mods."), state: .no
                    ),
                .init(
                    id: "renderer", symbol: "cpu", title: metal ? "Metal" : c.renderer.capitalized,
                    detail: metal
                        ? String(localized: "Drawn with Apple Metal, the fastest renderer on iPhone and iPad.")
                        : String(localized: "Uses the \(c.renderer.capitalized) renderer."),
                    state: .yes),
            ]
        }
    }

    /// Icon plus words; unsupported ones are muted, never color alone.
    struct FeatureChip: View {
        let feature: PresetFeature
        @ScaledMetric(relativeTo: .caption2) private var icon: CGFloat = 10
        var body: some View {
            HStack(spacing: 4) {
                Image(systemName: feature.symbol).font(.system(size: icon, weight: .semibold))
                Text(verbatim: feature.title).cofreFont(.badge).lineLimit(1)
                if feature.state == .experimental {
                    Text("Experimental").cofreFont(.badge).foregroundStyle(Color.cofre.warn).lineLimit(1)
                }
            }
            .foregroundStyle(feature.state == .no ? Color.cofre.muted : Color.cofre.ink)
            .padding(.horizontal, 6).padding(.bottom, 1)
            .frame(minHeight: 21)
            .background(
                feature.state == .no ? Color.cofre.well : Color.cofre.tint(feature.state == .yes ? .success : .warn)
            )
            .overlay { Rectangle().strokeBorder(Color.cofre.outline, lineWidth: 2) }
            .accessibilityElement(children: .combine)
        }
    }

    struct PresetStatusBadge: View {
        let status: CofrePreset.Status
        var body: some View {
            switch status {
            case .recommended: Badge("Recommended", tone: .success)
            case .experimental: Badge("Experimental", tone: .warn)
            }
        }
    }

    /// The instance's look: its scene with the loader's mark, the same art its detail page will show.
    struct PresetArt: View {
        let preset: CofrePreset
        /// `nil` fills the width.
        var width: CGFloat?
        let height: CGFloat
        var glyph: CGFloat = 28
        var body: some View {
            PixelScene(
                seed: InstanceIcon.stableHash(preset.id) % 50,
                pixels: .init(width: (width ?? 400) / 2, height: height / 2)
            )
            .frame(width: width, height: height).frame(maxWidth: width == nil ? .infinity : nil).clipped()
            .overlay(alignment: .bottomLeading) {
                PixelIcon(preset.loader.glyph, size: glyph).shadow(color: .black, radius: 0, y: 2).padding(6)
            }
            .overlay { Rectangle().strokeBorder(Color.cofre.outline, lineWidth: 2) }
            .accessibilityHidden(true)
        }
    }

    // MARK: Chooser

    struct PresetChooser: View {
        let open: (CofrePreset) -> Void
        let custom: () -> Void
        @Environment(\.dynamicTypeSize) private var typeSize

        var body: some View {
            VStack(spacing: 0) {
                SheetHeader("New instance")
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ready to play, set up for iPhone and iPad. Tap one to see what's inside.")
                            .cofreFont(.secondary).foregroundStyle(Color.cofre.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(PresetCatalog.presets) { preset in
                            Button {
                                open(preset)
                            } label: {
                                card(preset)
                            }
                            .buttonStyle(RowButtonStyle())
                            .accessibilityHint(Text("Shows what's included"))
                        }
                        SectionLabel("Or build your own")
                        Button(action: custom) {
                            Row(
                                "Custom instance", subtitle: "Any version and loader",
                                leading: { PixelIcon(.gear, size: 28) }, trailing: { Chevron() })
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                    .padding(16)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
            }
        }

        private func card(_ preset: CofrePreset) -> some View {
            let stacked = typeSize.isAccessibilitySize
            return VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    if !stacked { PresetArt(preset: preset, width: 64, height: 64, glyph: 24) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: preset.name).cofreFont(.rowTitle).foregroundStyle(Color.cofre.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        FlowRow(spacing: 4) {
                            Badge(loader: preset.loader, version: preset.gameVersion)
                            PresetStatusBadge(status: preset.status)
                        }
                        Text(verbatim: preset.pitch).cofreFont(.caption).foregroundStyle(Color.cofre.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Chevron()
                }
                FlowRow(spacing: 4) {
                    ForEach(PresetFeature.list(for: preset)) { FeatureChip(feature: $0) }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .block(.panel)
            .blockHover()
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Preview

    struct PresetPreview: View {
        let preset: CofrePreset
        let back: () -> Void
        let finish: (InstanceSummary) async -> Void
        @Environment(CofreStore.self) private var store
        @Environment(\.widthClass) private var width
        @State private var creating = false
        @ScaledMetric(relativeTo: .body) private var icon: CGFloat = 15

        var body: some View {
            VStack(spacing: 0) {
                SheetHeader(LocalizedStringKey(preset.name), close: back)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        PresetArt(preset: preset, height: width == .compact ? 110 : 140, glyph: 40)
                        FlowRow(spacing: 4) {
                            Badge(loader: preset.loader, version: preset.gameVersion)
                            PresetStatusBadge(status: preset.status)
                        }
                        Text(verbatim: preset.about ?? preset.pitch).cofreFont(.body).foregroundStyle(
                            Color.cofre.inkSoft
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        ListSection("What it can do", spacing: 4) {
                            ForEach(PresetFeature.list(for: preset)) { featureRow($0) }
                        }
                        ListSection(
                            preset.pinnedMods.isEmpty ? LocalizedStringKey("Mods") : "Included mods", spacing: 4
                        ) {
                            if preset.pinnedMods.isEmpty {
                                Text("None. Add mods any time from Mods.").cofreFont(.caption)
                                    .foregroundStyle(Color.cofre.muted)
                            }
                            ForEach(preset.pinnedMods, id: \.project) { modRow($0) }
                        }
                    }
                    .padding(16)
                }
                VStack(spacing: 8) {
                    if creating { Row("Setting up \(preset.name)…", leading: { Spinner() }) }
                    // Here, not on the page banner the sheet would hide.
                    if let error = store.lastError, !creating { Banner(error, icon: .cross, tone: .danger) }
                    BlockButton("Create", role: .primary, isLoading: creating) { create() }
                        .keyboardShortcut(.defaultAction)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Color.cofre.panel)
                .overlay(alignment: .top) { Color.cofre.outline.frame(height: 2) }
            }
        }

        private func featureRow(_ f: PresetFeature) -> some View {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: f.symbol).font(.system(size: icon, weight: .semibold))
                    .foregroundStyle(f.state == .no ? Color.cofre.muted : Color.cofre.accent)
                    .frame(width: icon * 1.6, height: icon * 1.6)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(verbatim: f.title).cofreFont(.rowTitle)
                            .foregroundStyle(f.state == .no ? Color.cofre.inkSoft : Color.cofre.ink)
                        switch f.state {
                        case .no: Badge("No")
                        case .experimental: Badge("Experimental", tone: .warn)
                        case .yes: EmptyView()
                        }
                    }
                    Text(verbatim: f.detail).cofreFont(.caption).foregroundStyle(Color.cofre.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 11).padding(.vertical, 9)
            .block(.panel)
            .accessibilityElement(children: .combine)
        }

        private func modRow(_ mod: CofrePreset.Mod) -> some View {
            let info = PresetCatalog.modInfo[mod.slug]
            return HStack(alignment: .top, spacing: 10) {
                // Cofre's own jar has no Modrinth icon: the Metal ore stands in.
                ModIcon(source: info?.icon.map { .remote($0, tint: nil) } ?? .placeholder(nil), size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: info?.name ?? mod.slug).cofreFont(.rowTitle).foregroundStyle(Color.cofre.ink)
                    Text(verbatim: info?.summary ?? "").cofreFont(.caption).foregroundStyle(Color.cofre.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 11).padding(.vertical, 8)
            .block(.panel)
            .accessibilityElement(children: .combine)
        }

        private func create() {
            guard !creating else { return }
            creating = true
            Task {
                let made = await store.createPreset(preset)
                creating = false
                guard let made else { return }
                await finish(made)
            }
        }
    }
#endif
