// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

/// The release and Developer builds share one keyboard mode and one recovery
/// record. Only the process holding this lock can change either of them.
/// Access is confined to the main thread by FunctionKeyService.
final class FunctionKeyOwnership {
    enum Acquisition: Equatable {
        case acquired, busy, unavailable
    }

    static let didReleaseNotification = Notification.Name("com.vorssaint.function-keys.ownershipReleased")

    static var sharedDirectory: URL? {
        PrivateFileStore.containerURL?.deletingLastPathComponent()
            .appendingPathComponent("com.vorssaint.function-keys", isDirectory: true)
    }

    var recoveryURL: URL { directory.appendingPathComponent("FunctionKeyRecovery.json") }
    var isHeld: Bool { descriptor >= 0 }

    private let directory: URL
    private let notifyRelease: () -> Void
    private var descriptor: Int32 = -1

    init(directory: URL, notifyRelease: @escaping () -> Void = {
        DistributedNotificationCenter.default().postNotificationName(
            FunctionKeyOwnership.didReleaseNotification, object: nil, userInfo: nil, deliverImmediately: true)
    }) {
        self.directory = directory
        self.notifyRelease = notifyRelease
    }

    deinit { release() }

    func acquire() -> Acquisition {
        if isHeld { return .acquired }
        var info = stat()
        if lstat(directory.path, &info) == 0 {
            guard (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == geteuid() else { return .unavailable }
        }
        guard PrivateFileStore.createDirectory(at: directory, container: directory) else { return .unavailable }
        let parent = Darwin.open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard parent >= 0 else { return .unavailable }
        defer { Darwin.close(parent) }

        let candidate = openat(parent, "Ownership.lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, 0o600)
        guard candidate >= 0 else { return .unavailable }
        guard fstat(candidate, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == geteuid(), info.st_nlink == 1, info.st_mode & 0o077 == 0 else {
            Darwin.close(candidate)
            return .unavailable
        }
        guard flock(candidate, LOCK_EX | LOCK_NB) == 0 else {
            let isBusy = errno == EWOULDBLOCK
            Darwin.close(candidate)
            return isBusy ? .busy : .unavailable
        }
        descriptor = candidate
        return .acquired
    }

    func release() {
        guard isHeld else { return }
        // Closing releases flock. Leave the file in place so every process
        // still opens the same inode when ownership is transferred.
        Darwin.close(descriptor)
        descriptor = -1
        notifyRelease()
    }
}
