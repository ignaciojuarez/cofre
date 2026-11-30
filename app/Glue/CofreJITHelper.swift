import Darwin
import Foundation
import UIKit

/// Free Apple IDs can't sign Cofre's VPN extension, so two outside apps stand in for it: LocalDevVPN (the loopback
/// tunnel, App Store) and StikDebug (the debugger). Cofre hands StikDebug its own pid and TXM script (CofreTXM.js),
/// so Air's JIT protocol is unchanged. Llave gives StikDebug the pairing key along with Cofre's.
@MainActor
enum CofreJITHelper {
    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// No Packet Tunnel entitlement (free Apple ID, most re-signers): Cofre's built-in VPN and JIT can't run.
    /// No profile (simulator, stripped installs) keeps the old blocked checks.
    static var isNeeded: Bool { isForced || ProvisioningProfile.current.map { !$0.hasPacketTunnel } ?? false }
    /// `-cofreForceJITHelper 1` tries this path on a paid-signed build; Cofre's own tunnel then stays off.
    nonisolated static var isForced: Bool { UserDefaults.standard.bool(forKey: "cofreForceJITHelper") }

    /// Needs `stikdebug` in LSApplicationQueriesSchemes (scripts/update-info-plist.py).
    static var isInstalled: Bool { UIApplication.shared.canOpenURL(URL(string: "stikdebug://")!) }

    /// LocalDevVPN's tunnel: an up utun interface with a 10.7.x.x address. Cofre's own tunnel never runs in this mode.
    nonisolated static var isVPNOn: Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return false }
        defer { freeifaddrs(list) }
        var next = list
        while let entry = next?.pointee {
            next = entry.ifa_next
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                entry.ifa_flags & UInt32(IFF_UP) != 0, String(cString: entry.ifa_name).hasPrefix("utun")
            else { continue }
            let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            }
            // 10.7.0.2 is Cofre's own tunnel, which can still be up when the path is forced.
            if ip >> 16 == 0x0A07, !(isForced && ip == 0x0A07_0002) { return true }
        }
        return false
    }

    /// `stikdebug://enable-jit` with Cofre's pid, bundle ID (re-signers rename it) and script as base64url.
    static func url(pid: Int32, bundleID: String, script: Data) -> URL? {
        let encoded = script.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var c = URLComponents()
        c.scheme = "stikdebug"
        c.host = "enable-jit"
        c.queryItems = [
            URLQueryItem(name: "bundle-id", value: bundleID), URLQueryItem(name: "pid", value: String(pid)),
            URLQueryItem(name: "script-data", value: encoded),
        ]
        return c.url
    }

    /// Opens StikDebug, then waits (the user switches back) until it has attached: CS_DEBUGGED. Only Play calls this:
    /// CS_DEBUGGED outlives the debugger, so an earlier test attach would let Play skip StikDebug after it closed.
    static func enable(pid: Int32, isEnabled: () -> Bool) async throws {
        guard isInstalled else { throw Failure(String(localized: "Install StikDebug to turn on JIT.")) }
        guard
            let script = Bundle(for: CofreJIT.self).url(forResource: "CofreTXM", withExtension: "js")
                .flatMap({ try? Data(contentsOf: $0) }),
            let url = url(pid: pid, bundleID: Bundle.main.bundleIdentifier ?? "com.ignacio.cofre", script: script)
        else { throw Failure(String(localized: "Cofre's JIT script is missing. Reinstall Cofre.")) }
        guard await UIApplication.shared.open(url) else {
            throw Failure(String(localized: "StikDebug didn't open. Open it once, then try again."))
        }
        NSLog("[Cofre] JIT requested from StikDebug pid=%d", pid)
        let deadline = Date().addingTimeInterval(120)
        while !isEnabled() {
            guard Date() < deadline else {
                throw Failure(
                    String(localized: "StikDebug didn't turn on JIT. Check LocalDevVPN is on, then try again."))
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        NSLog("[Cofre] JIT enabled by StikDebug pid=%d", pid)
    }
}
