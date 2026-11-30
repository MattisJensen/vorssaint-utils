// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import IOKit
import IOKit.hidsystem

/// Changes the keyboard driver's runtime Fn mode when keyboard focus moves.
/// All work runs on the main thread. The saved macOS setting is never written.
final class FunctionKeyService: ObservableObject {
    static let shared = FunctionKeyService()

    @Published private(set) var hasError = false

    private struct Recovery: Codable {
        let bootSession: UUID
        let override: FunctionKeyOverride
    }

    private static let recoveryURL = PrivateFileStore.containerURL?
        .appendingPathComponent("FunctionKeyRecovery.json")
    private static let bootSession: UUID? = {
        let key = "kern.bootsessionuuid"
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(key, &bytes, &size, nil, 0) == 0 else { return nil }
        return UUID(uuidString: String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self))
    }()

    private static var hasRecovery: Bool {
        recoveryURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    private var recovery: Recovery?
    private let workspace = NSWorkspace.shared
    private var observers: [NSObjectProtocol] = []
    private var rules: [String: FunctionKeyMode] = [:]
    private var sleeping = false

    private init() {
        if let url = Self.recoveryURL, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode(Recovery.self, from: data),
           saved.override.baseline != saved.override.applied {
            if saved.bootSession == Self.bootSession {
                recovery = saved
            } else if Self.bootSession != nil {
                try? FileManager.default.removeItem(at: url)
            }
        }
        SessionActivity.shared.onChange { [weak self] active in
            if active {
                self?.refresh()
            } else {
                self?.update(requested: nil)
            }
        }
    }

    static func recoverAtLaunch() {
        guard hasRecovery else { return }
        let service = shared
        service.observeWorkspaceIfNeeded()
        if SessionActivity.shared.isActive { service.update(requested: nil) }
    }

    static func restoreBeforeTermination() {
        guard AppFeature.functionKeys.isAvailable || hasRecovery else { return }
        let service = shared
        service.rules.removeAll()
        service.stopObservingWorkspace()
        if SessionActivity.shared.isActive { service.update(requested: nil) }
    }

    func syncWithPreferences() {
        let defaults = UserDefaults.standard
        rules = AppFeature.functionKeys.isAvailable && defaults.bool(forKey: DefaultsKey.functionKeysEnabled)
            ? FunctionKeyMode.rules(from: defaults.dictionary(forKey: DefaultsKey.functionKeyRules)) : [:]
        if rules.isEmpty && recovery == nil {
            stopObservingWorkspace()
            hasError = false
        } else {
            observeWorkspaceIfNeeded()
            refresh()
        }
    }

    private func observeWorkspaceIfNeeded() {
        guard observers.isEmpty, !rules.isEmpty || recovery != nil else { return }
        let center = workspace.notificationCenter
        observers = [
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                               object: nil, queue: .main) { [weak self] _ in
                // Read focus after the activation, including when several apps switch in one turn.
                DispatchQueue.main.async { [weak self] in self?.refresh() }
            },
            center.addObserver(forName: NSWorkspace.willSleepNotification,
                               object: nil, queue: .main) { [weak self] _ in
                self?.sleeping = true
                self?.refresh()
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification,
                               object: nil, queue: .main) { [weak self] _ in
                self?.sleeping = false
                self?.refresh()
            },
        ]
    }

    private func stopObservingWorkspace() {
        for observer in observers { workspace.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        sleeping = false
    }

    private func refresh() {
        guard SessionActivity.shared.isActive else { return }
        let bundleID = sleeping ? nil : workspace.frontmostApplication?.bundleIdentifier
        update(requested: bundleID.flatMap { rules[$0] })
    }

    private func update(requested: FunctionKeyMode?) {
        guard requested != nil || recovery != nil else { return }
        // Retry an outstanding restoration on activation or wake even if there are no rules left.
        defer {
            if rules.isEmpty && recovery == nil { stopObservingWorkspace() }
        }
        hasError = !withHIDSystem { connection in
            guard let current = Self.readMode(connection) else { return false }
            let (target, next) = FunctionKeyOverride.transition(
                current: current, requested: requested, previous: recovery?.override)
            // Record the baseline before changing the driver. If Vorssaint is
            // killed, the next launch can still return the mode to macOS.
            if let next, next != recovery?.override {
                guard saveRecovery(next) else { return false }
            }
            if target != current {
                guard IOHIDSetCFTypeParameter(connection, kIOHIDFKeyModeKey as CFString,
                                              target.hidValue as CFNumber) == KERN_SUCCESS,
                      Self.readMode(connection) == target else { return false }
            }
            if next == nil, recovery != nil {
                guard let url = Self.recoveryURL, (try? FileManager.default.removeItem(at: url)) != nil else {
                    return false
                }
                recovery = nil
            }
            return true
        }
    }

    private func saveRecovery(_ override: FunctionKeyOverride) -> Bool {
        guard let bootSession = Self.bootSession, let url = Self.recoveryURL,
              PrivateFileStore.createDirectory(at: url.deletingLastPathComponent()) else { return false }
        let record = Recovery(bootSession: bootSession, override: override)
        guard let data = try? JSONEncoder().encode(record), PrivateFileStore.write(data, to: url) else { return false }
        recovery = record
        return true
    }

    private func withHIDSystem(_ body: (io_connect_t) -> Bool) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection) == KERN_SUCCESS
        else { return false }
        defer { IOServiceClose(connection) }
        return body(connection)
    }

    private static func readMode(_ connection: io_connect_t) -> FunctionKeyMode? {
        var value: Unmanaged<CFTypeRef>?
        guard IOHIDCopyCFTypeParameter(connection, kIOHIDFKeyModeKey as CFString, &value) == KERN_SUCCESS,
              let number = value?.takeRetainedValue() as? NSNumber else { return nil }
        return FunctionKeyMode(hidValue: number.intValue)
    }
}
