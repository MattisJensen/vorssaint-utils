// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import IOKit
import IOKit.hidsystem
import SystemConfiguration

/// Changes the keyboard driver's runtime Fn mode when keyboard focus moves.
/// All work runs on the main thread. The saved macOS setting is never written.
final class FunctionKeyService: ObservableObject {
    static let shared = FunctionKeyService()

    @Published private(set) var hasError = false

    private struct Recovery: Codable {
        let bootSession: UUID
        let override: FunctionKeyOverride
    }

    private enum UpdateResult { case done, busy, failed }

    private static var initialized = false
    private static let ownershipLock = FunctionKeyOwnership.sharedDirectory.map { FunctionKeyOwnership(directory: $0) }
    private static let legacyRecoveryURL = PrivateFileStore.containerURL?
        .appendingPathComponent("FunctionKeyRecovery.json")
    private static let bootSession: UUID? = {
        let key = "kern.bootsessionuuid"
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(key, &bytes, &size, nil, 0) == 0 else { return nil }
        return UUID(uuidString: String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self))
    }()

    private var ownership: FunctionKeyOwnership? { Self.ownershipLock }
    private var recovery: Recovery?
    private let workspace = NSWorkspace.shared
    private var observers: [NSObjectProtocol] = []
    private var releaseObserver: NSObjectProtocol?
    private var rules: [String: FunctionKeyMode] = [:]
    private var sleeping = false
    private var suspendedForUninstall = false
    private var retry: DispatchWorkItem?
    private var failedAttempts = 0
    private var recoveryPending = false
    private var waitingForOwnership = false

    private init() {
        Self.initialized = true
        SessionActivity.shared.onChange { [weak self] active in
            if active {
                self?.refresh()
            } else {
                self?.leaveSession()
            }
        }
    }

    static func recoverAtLaunch() {
        guard hasJournal else { return }
        let service = shared
        service.recoveryPending = true
        service.observeWorkspaceIfNeeded()
        service.refresh()
    }

    static func restoreBeforeTermination() {
        guard initialized || hasJournal else { return }
        let service = shared
        service.stopObservingWorkspace()
        _ = service.update(requested: nil)
        service.releaseOwnership()
    }

    /// Full uninstall must not remove a legacy record before the mode it owns is restored.
    static func suspendForUninstall() -> Bool {
        let service = shared
        service.suspendedForUninstall = true
        service.stopObservingWorkspace()
        switch service.update(requested: nil) {
        case .done: return true
        case .busy: return !Self.fileExists(at: Self.legacyRecoveryURL)
        case .failed: return false
        }
    }

    static func resumeAfterFailedUninstall() {
        guard initialized else { return }
        let service = shared
        guard service.suspendedForUninstall else { return }
        service.suspendedForUninstall = false
        if hasJournal { service.recoveryPending = true }
        service.syncWithPreferences()
    }

    func syncWithPreferences() {
        guard !suspendedForUninstall else { return }
        let defaults = UserDefaults.standard
        rules = AppFeature.functionKeys.isAvailable && defaults.bool(forKey: DefaultsKey.functionKeysEnabled)
            ? FunctionKeyMode.rules(from: defaults.dictionary(forKey: DefaultsKey.functionKeyRules)) : [:]
        if !rules.isEmpty || ownership?.isHeld == true || recoveryPending {
            observeWorkspaceIfNeeded()
            refresh()
        } else {
            stopObservingWorkspace()
            hasError = false
        }
    }

    private func observeWorkspaceIfNeeded() {
        guard observers.isEmpty else { return }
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
        releaseObserver = DistributedNotificationCenter.default().addObserver(
            forName: FunctionKeyOwnership.didReleaseNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.waitingForOwnership else { return }
            self.refresh()
        }
    }

    private func stopObservingWorkspace() {
        for observer in observers { workspace.notificationCenter.removeObserver(observer) }
        observers.removeAll()
        if let releaseObserver {
            DistributedNotificationCenter.default().removeObserver(releaseObserver)
            self.releaseObserver = nil
        }
        retry?.cancel()
        retry = nil
        waitingForOwnership = false
        sleeping = false
    }

    private func leaveSession() {
        guard ownership?.isHeld == true else { return }
        retry?.cancel()
        retry = nil
        // The new user might already be active by the time this notice arrives.
        // If so, keep our journal for the next activation and leave their mode alone.
        _ = update(requested: nil)
        recoveryPending = Self.hasJournal
        releaseOwnership()
    }

    private func refresh(retrying: Bool = false) {
        guard !suspendedForUninstall, !observers.isEmpty else { return }
        retry?.cancel()
        retry = nil
        waitingForOwnership = false
        if !retrying { failedAttempts = 0 }
        guard SessionActivity.shared.isActive, Self.isOnConsole else { return }
        let bundleID = sleeping ? nil : workspace.frontmostApplication?.bundleIdentifier
        let requested = bundleID.flatMap { rules[$0] }
        guard requested != nil || ownership?.isHeld == true || recoveryPending else { return }
        let result = update(requested: requested)
        hasError = result == .failed
        switch result {
        case .done:
            recoveryPending = false
        case .busy:
            recoveryPending = Self.fileExists(at: Self.legacyRecoveryURL)
            // Normal release wakes us through the notification. A slow check
            // also picks up the lock if the owning process exits abruptly.
            waitingForOwnership = requested != nil || recoveryPending
            if waitingForOwnership { scheduleRetry(after: 1) }
        case .failed:
            if failedAttempts < 3 {
                failedAttempts += 1
                scheduleRetry(after: 0.25 * Double(failedAttempts))
            }
        }
        if rules.isEmpty && ownership?.isHeld != true && !recoveryPending {
            stopObservingWorkspace()
        }
    }

    private func scheduleRetry(after delay: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.refresh(retrying: true) }
        retry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static var hasJournal: Bool {
        fileExists(at: ownershipLock?.recoveryURL) || fileExists(at: legacyRecoveryURL)
    }

    private static func fileExists(at url: URL?) -> Bool {
        guard let url else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    private func update(requested: FunctionKeyMode?) -> UpdateResult {
        guard requested != nil || ownership?.isHeld == true || Self.hasJournal else { return .done }
        guard Self.isOnConsole, let ownership else { return .failed }
        if !ownership.isHeld {
            switch ownership.acquire() {
            case .busy: return .busy
            case .unavailable: return .failed
            case .acquired: break
            }
            guard loadRecovery(into: ownership.recoveryURL) else {
                releaseOwnership()
                return .failed
            }
        }
        if requested == nil && recovery == nil {
            releaseOwnership()
            return .done
        }
        let updated = withHIDSystem { connection in
            guard let current = Self.readMode(connection) else { return false }
            let (target, next) = FunctionKeyOverride.transition(
                current: current, requested: requested, savedSystemMode: Self.savedSystemMode(),
                previous: recovery?.override)
            // A crash between this write and the driver update leaves enough
            // information for the next process that acquires the lock.
            if let next, next != recovery?.override {
                guard let bootSession = Self.bootSession,
                      saveRecovery(Recovery(bootSession: bootSession, override: next), to: ownership.recoveryURL)
                else { return false }
            }
            if target != current {
                guard Self.isOnConsole,
                      IOHIDSetCFTypeParameter(connection, kIOHIDFKeyModeKey as CFString,
                                              target.hidValue as CFNumber) == KERN_SUCCESS,
                      Self.readMode(connection) == target else { return false }
            }
            if next == nil, recovery != nil {
                guard removeRecord(at: ownership.recoveryURL) else { return false }
                recovery = nil
            }
            return true
        }
        guard updated else { return .failed }
        if requested == nil { releaseOwnership() }
        return .done
    }

    private func loadRecovery(into url: URL) -> Bool {
        guard let bootSession = Self.bootSession else { return false }
        do {
            for candidate in [url, Self.legacyRecoveryURL].compactMap({ $0 }) where Self.fileExists(at: candidate) {
                let saved = try JSONDecoder().decode(Recovery.self, from: Data(contentsOf: candidate))
                if recovery == nil, saved.bootSession == bootSession, saved.override.baseline != saved.override.applied {
                    if candidate == url {
                        recovery = saved
                    } else if !saveRecovery(saved, to: url) {
                        return false
                    }
                }
                if candidate != url || recovery == nil {
                    guard removeRecord(at: candidate) else { return false }
                }
            }
            return true
        } catch {
            return false
        }
    }

    private func saveRecovery(_ record: Recovery, to url: URL) -> Bool {
        guard let data = try? JSONEncoder().encode(record), PrivateFileStore.write(data, to: url) else { return false }
        recovery = record
        return true
    }

    private func removeRecord(at url: URL) -> Bool {
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return !Self.fileExists(at: url)
        }
    }

    private func releaseOwnership() {
        recovery = nil
        ownership?.release()
    }

    private static var isOnConsole: Bool {
        var uid: uid_t = 0
        guard SCDynamicStoreCopyConsoleUser(nil, &uid, nil) != nil else { return false }
        return uid == getuid()
    }

    private static func savedSystemMode() -> FunctionKeyMode? {
        let key = "com.apple.keyboard.fnState" as CFString
        // Refresh the global preference cache before reading another process's updates.
        guard CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser,
                                      kCFPreferencesAnyHost) else { return nil }
        let saved = CFPreferencesCopyValue(key, kCFPreferencesAnyApplication,
                                          kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return (saved as? Bool ?? false) ? .standard : .media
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
