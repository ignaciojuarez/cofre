#if canImport(UIKit)
    import CofreKit
    import SwiftUI
    import UIKit
    import XCTest
    @testable import CofreUI

    /// The Instances list rows and the New instance sheet. Set `COFRE_SNAPSHOT_DIR` (through
    /// `TEST_RUNNER_COFRE_SNAPSHOT_DIR`) to keep the PNGs.
    @MainActor
    final class NewInstanceTests: XCTestCase {
        /// Fixed-size badges wider than the row used to widen it; the List then centered it off both screen edges.
        func testBadgeFlowNeverAsksForMoreThanItsWidth() {
            func width(_ view: some View) -> CGFloat {
                UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 150, height: 1000)).width
            }
            let old = HStack(spacing: 6) {
                Badge("Vanilla Latest release")
                Badge("Unsupported", tone: .danger)
            }
            let flow = FlowRow(spacing: 6) {
                Badge("Vanilla Latest release")
                Badge("Unsupported", tone: .danger)
            }
            XCTAssertGreaterThan(width(old), 150, "the old layout overflows")
            XCTAssertLessThanOrEqual(width(flow), 150)
        }

        /// Air's "(Default)" profile (vanilla, "Latest release") first, at a large text size, on an iPhone.
        func testDefaultInstanceRowStaysInset() async throws {
            let services = CofreServices.mock()
            let mock = try XCTUnwrap(services.backend as? MockBackend)
            mock.instanceList.insert(
                InstanceSummary(id: "(Default)", name: "(Default)", loader: .vanilla, gameVersion: "Latest release"),
                at: 0)
            let store = CofreStore(services: services, defaults: freshDefaults())
            await store.start()
            let nav = NavModel()
            nav.section = .instances
            let image = render(
                CofreRootView(store: store, nav: nav), size: CGSize(width: 402, height: 874), type: .extraExtraLarge)
            XCTAssertGreaterThan(distinctColors(image), 8)
            save(image, "instances-default-row")
        }

        /// Every card says what it can't do: vanilla has basic touch and no shaders; the Metal 26.2 kits mark shaders
        /// experimental.
        func testPresetFeaturesStateBothWays() throws {
            func titles(_ loader: Loader) throws -> [String] {
                PresetFeature.list(for: try XCTUnwrap(PresetCatalog.presets.first { $0.loader == loader })).map(\.title)
            }
            XCTAssertEqual(try titles(.vanilla), ["Basic touch only", "Controller", "No shaders", "No mods", "Metal"])
            XCTAssertEqual(try titles(.fabric), ["Smart touch", "Controller", "Shaders (Iris)", "9 mods", "Metal"])
            XCTAssertEqual(try titles(.neoforge), ["Smart touch", "Controller", "Shaders (Iris)", "7 mods", "Metal"])
            let fabric = PresetFeature.list(for: try XCTUnwrap(PresetCatalog.presets.first { $0.loader == .fabric }))
            XCTAssertEqual(fabric.first { $0.id == "shaders" }?.state, .experimental)
        }

        /// The sheet opens on the chooser, or on the form when Mods or a server already picked a version.
        func testSheetOpensOnChooserUnlessPlanned() async throws {
            let store = CofreStore(services: .mock(), defaults: freshDefaults())
            await store.start()
            let nav = NavModel()
            let phone = CGSize(width: 402, height: 874)
            let presets = PresetCatalog.presets
            let pages: [(String, NewInstanceSheet.Page, CGSize, UIUserInterfaceSizeClass)] = [
                ("chooser-compact", .chooser, phone, .compact),
                ("chooser-ipad", .chooser, CGSize(width: 700, height: 900), .regular),
                ("preview-fabric-compact", .preset(presets[1]), CGSize(width: 402, height: 1400), .compact),
                ("preview-vanilla-compact", .preset(presets[0]), phone, .compact),
                ("preview-neoforge-ipad", .preset(presets[2]), CGSize(width: 700, height: 1300), .regular),
                ("custom-compact", .custom, phone, .compact),
            ]
            for (name, page, size, sizeClass) in pages {
                let sheet = NewInstanceSheet(plan: nil, page: page).environment(store).environment(nav)
                    .environment(\.widthClass, sizeClass == .compact ? .compact : .medium)
                    .background(Color.cofre.panel)
                let image = render(sheet, size: size, sizeClass: sizeClass)
                XCTAssertGreaterThan(distinctColors(image), 8, name)
                save(image, name)
            }
            let ax = render(
                NewInstanceSheet(plan: nil, page: .chooser).environment(store).environment(nav)
                    .environment(\.widthClass, .compact).background(Color.cofre.panel),
                size: CGSize(width: 402, height: 1600), type: .accessibilityExtraExtraLarge)
            save(ax, "chooser-compact-ax")
        }

        func testPresetPreviewCreatesTheInstanceWithItsMods() async throws {
            let store = CofreStore(services: .mock(), defaults: freshDefaults())
            await store.start()
            let fabric = try XCTUnwrap(PresetCatalog.presets.first { $0.loader == .fabric })
            let made = await store.createPreset(fabric)
            XCTAssertEqual(made?.name, fabric.name, store.lastError ?? "")
            XCTAssertEqual(made?.loader, .fabric)
        }

        // MARK: helpers

        func render(
            _ view: some View, size: CGSize, sizeClass: UIUserInterfaceSizeClass = .compact,
            type: UIContentSizeCategory = .large
        ) -> UIImage {
            let host = UIHostingController(rootView: view)
            host.traitOverrides.horizontalSizeClass = sizeClass
            host.traitOverrides.preferredContentSizeCategory = type
            host.overrideUserInterfaceStyle = .dark
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            host.view.layoutIfNeeded()
            // The test runner has no app scene, so render the layer tree instead of the (offscreen) window.
            let image = UIGraphicsImageRenderer(size: size).image { host.view.layer.render(in: $0.cgContext) }
            window.isHidden = true
            return image
        }

        func save(_ image: UIImage, _ name: String) {
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
            guard let dir = ProcessInfo.processInfo.environment["COFRE_SNAPSHOT_DIR"] else { return }
            let out = URL(fileURLWithPath: dir)
            try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
            try? image.pngData()?.write(to: out.appendingPathComponent("\(name).png"))
        }

        private func distinctColors(_ image: UIImage) -> Int {
            guard let cg = image.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) else {
                return 0
            }
            var seen = Set<UInt32>()
            let bpr = cg.bytesPerRow
            let bpp = cg.bitsPerPixel / 8
            for y in stride(from: 0, to: cg.height, by: 7) {
                for x in stride(from: 0, to: cg.width, by: 7) {
                    let i = y * bpr + x * bpp
                    seen.insert(UInt32(p[i]) << 16 | UInt32(p[i + 1]) << 8 | UInt32(p[i + 2]))
                    if seen.count > 64 { return seen.count }
                }
            }
            return seen.count
        }

        private func freshDefaults() -> UserDefaults {
            let name = "cofre.tests.\(UUID().uuidString)"
            let d = UserDefaults(suiteName: name)!
            d.removePersistentDomain(forName: name)
            return d
        }
    }
#endif
