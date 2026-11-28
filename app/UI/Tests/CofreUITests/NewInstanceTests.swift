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
            XCTAssertGreaterThan(
                width(HStack(spacing: 6) { Badge("Vanilla Latest release"); Badge("Unsupported", tone: .danger) }), 150,
                "the old layout overflows")
            XCTAssertLessThanOrEqual(
                width(FlowRow(spacing: 6) { Badge("Vanilla Latest release"); Badge("Unsupported", tone: .danger) }), 150)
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
            let bpr = cg.bytesPerRow, bpp = cg.bitsPerPixel / 8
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
