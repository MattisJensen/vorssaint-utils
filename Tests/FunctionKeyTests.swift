// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

enum FunctionKeyTests {
    static func run(_ suite: TestSuite) {
        let rules = FunctionKeyMode.rules(from: [
            "com.example.editor": "standard", "com.example.player": "media",
            "com.example.old": "unknown", "com.example.broken": true, "": "media"
        ])
        suite.expect(rules == ["com.example.editor": .standard, "com.example.player": .media],
                     "only recognized modes for identified apps enter the rules")
        suite.expect(FunctionKeyMode.rules(from: nil).isEmpty,
                     "an older installation starts without app rules")
        suite.expect(FunctionKeyMode(hidValue: 1) == .standard && FunctionKeyMode(hidValue: 0) == .media
                     && FunctionKeyMode(hidValue: 2) == nil,
                     "driver mode values map to the native function-row choices")

        for baseline in FunctionKeyMode.allCases {
            let alternate: FunctionKeyMode = baseline == .standard ? .media : .standard
            let start = FunctionKeyOverride.transition(current: baseline, requested: alternate,
                                                       savedSystemMode: baseline, previous: nil)
            suite.expect(start.target == alternate && start.next?.baseline == baseline,
                         "an app can override either macOS mode, preserving the original")
            let between = FunctionKeyOverride.transition(current: alternate, requested: alternate,
                                                         savedSystemMode: baseline, previous: start.next)
            suite.expect(between.target == alternate && between.next == start.next,
                         "apps with the same rule share the original baseline")
            for requested in [nil, baseline] as [FunctionKeyMode?] {
                let stop = FunctionKeyOverride.transition(current: alternate, requested: requested,
                                                          savedSystemMode: baseline, previous: start.next)
                suite.expect(stop.target == baseline && stop.next == nil,
                             "an unlisted app, disabled feature, or baseline rule restores the original mode")
            }
            let changed = FunctionKeyOverride.transition(current: baseline, requested: nil,
                                                         savedSystemMode: baseline, previous: start.next)
            suite.expect(changed.target == baseline && changed.next == nil,
                         "a stale recovery record does not undo a change already made by macOS")
            let same = FunctionKeyOverride.transition(current: baseline, requested: baseline,
                                                      savedSystemMode: baseline, previous: nil)
            suite.expect(same.target == baseline && same.next == nil,
                         "a rule matching the live mode needs no recovery record")
            let savedChanged = FunctionKeyOverride.transition(current: alternate, requested: nil,
                                                              savedSystemMode: alternate, previous: start.next)
            suite.expect(savedChanged.target == alternate && savedChanged.next == nil,
                         "a new saved macOS choice matching the live override is preserved")
            let ruleContinues = FunctionKeyOverride.transition(current: alternate, requested: baseline,
                                                                savedSystemMode: alternate, previous: start.next)
            suite.expect(ruleContinues.target == baseline && ruleContinues.next?.baseline == alternate,
                         "a rule can temporarily override the new macOS choice")
            let temporarilyUnreadable = FunctionKeyOverride.transition(current: alternate, requested: alternate,
                                                                        savedSystemMode: nil, previous: start.next)
            suite.expect(temporarilyUnreadable.next == start.next,
                         "a temporarily unreadable system preference does not discard the saved baseline")
        }

        let legacy = Data(#"{"baseline":"media","applied":"standard"}"#.utf8)
        let saved = try? JSONDecoder().decode(FunctionKeyOverride.self, from: legacy)
        suite.expect(saved?.baseline == .media && saved?.applied == .standard && saved?.savedSystemMode == nil,
                     "recovery records from the first feature build are still readable")

        let exported = SettingsBackupSupport.exportKeys()
        suite.expect(exported.isSuperset(of: [DefaultsKey.functionKeysEnabled, DefaultsKey.functionKeyRules,
                                             AppFeature.functionKeys.availabilityKey]),
                     "availability, enabled state, and app rules travel in settings backups")
        suite.expect(AppFeature.functionKeys.group == .mouseKeyboard
                     && AppFeature.functionKeys.permissions.isEmpty
                     && !AppFeature.functionKeys.installedByDefault,
                     "Function Keys is an opt-in keyboard feature with no macOS privacy grant")
        let reference = FunctionKeyStrings.localized(.enUS)
        for language in AppLanguage.allCases {
            LocalizationTests.check(FunctionKeyStrings.localized(language), against: reference,
                                    name: "Function Keys (\(language.rawValue))", suite: suite)
        }
    }
}
