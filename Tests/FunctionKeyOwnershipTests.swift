// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum FunctionKeyOwnershipTests {
    static func run(_ suite: TestSuite) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let second = FunctionKeyOwnership(directory: directory, notifyRelease: {})
        var handoffs: [FunctionKeyOwnership.Acquisition] = []
        let first = FunctionKeyOwnership(directory: directory, notifyRelease: { handoffs.append(second.acquire()) })
        suite.expect(first.recoveryURL == second.recoveryURL, "owners share the same recovery record")
        suite.expect(first.acquire() == .acquired && first.acquire() == .acquired,
                     "the same owner can reenter without dropping its lock")
        suite.expect(second.acquire() == .busy && !second.isHeld, "an independent owner cannot acquire a held lock")
        let lockURL = directory.appendingPathComponent("Ownership.lock")
        func inode() -> NSNumber? {
            (try? FileManager.default.attributesOfItem(atPath: lockURL.path))?[.systemFileNumber] as? NSNumber
        }
        let initialInode = inode()
        first.release()
        first.release()
        suite.expect(handoffs == [.acquired] && second.isHeld,
                     "release notifies once and the waiting owner can acquire immediately")
        suite.expect(initialInode != nil && inode() == initialInode,
                     "the lock keeps its inode during ownership handoff")
        second.release()
        suite.expect(first.acquire() == .acquired, "the original owner can acquire again after handoff")
        first.release()
        second.release()

        let linkedDirectory = directory.appendingPathComponent("link")
        do {
            try FileManager.default.createSymbolicLink(at: linkedDirectory, withDestinationURL: directory)
            let linked = FunctionKeyOwnership(directory: linkedDirectory, notifyRelease: {})
            suite.expect(linked.acquire() == .unavailable, "ownership does not follow a symbolic-link directory")
        } catch {
            suite.expect(false, "could not create ownership directory link fixture: \(error)")
        }
    }
}
