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

/// The mode to give back when the last override ends. A change by macOS or
/// another tool replaces the baseline, so a stale record cannot undo it.
struct FunctionKeyOverride: Codable, Equatable {
    let baseline: FunctionKeyMode
    let applied: FunctionKeyMode

    static func transition(current: FunctionKeyMode, requested: FunctionKeyMode?,
                           previous: Self?) -> (target: FunctionKeyMode, next: Self?) {
        let baseline = previous.flatMap { $0.applied == current ? $0.baseline : nil } ?? current
        let target = requested ?? baseline
        return (target, target == baseline ? nil : Self(baseline: baseline, applied: target))
    }
}
