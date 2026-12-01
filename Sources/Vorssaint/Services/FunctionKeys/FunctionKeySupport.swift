// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The two native interpretations of the top row of an Apple keyboard.
enum FunctionKeyMode: String, CaseIterable, Codable {
    case standard, media

    var hidValue: Int { self == .standard ? 1 : 0 }

    init?(hidValue: Int) {
        switch hidValue {
        case 0: self = .media
        case 1: self = .standard
        default: return nil
        }
    }

    static func rules(from stored: [String: Any]?) -> [String: Self] {
        var rules: [String: Self] = [:]
        for (bundleID, value) in stored ?? [:] {
            guard !bundleID.isEmpty, let rawValue = value as? String,
                  let mode = Self(rawValue: rawValue) else { continue }
            rules[bundleID] = mode
        }
        return rules
    }
}

/// The live mode to give back and the saved macOS choice when we borrowed it.
struct FunctionKeyOverride: Codable, Equatable {
    let baseline: FunctionKeyMode
    let applied: FunctionKeyMode
    let savedSystemMode: FunctionKeyMode?

    static func transition(current: FunctionKeyMode, requested: FunctionKeyMode?,
                           savedSystemMode: FunctionKeyMode?, previous: Self?)
        -> (target: FunctionKeyMode, next: Self?) {
        let baseline: FunctionKeyMode
        if let savedSystemMode, let savedBefore = previous?.savedSystemMode, savedSystemMode != savedBefore {
            // A new preference can equal the live override, so comparing only
            // the live mode cannot tell whether we still own that value.
            baseline = savedSystemMode
        } else if let previous, previous.applied == current {
            baseline = previous.baseline
        } else {
            baseline = current
        }
        let target = requested ?? baseline
        let next = target == baseline ? nil : Self(baseline: baseline, applied: target,
                                                   savedSystemMode: savedSystemMode ?? previous?.savedSystemMode)
        return (target, next)
    }
}
