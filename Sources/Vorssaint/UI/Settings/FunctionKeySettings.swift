// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

struct FunctionKeySettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = FunctionKeyService.shared
    @AppStorage(DefaultsKey.functionKeysEnabled) private var enabled = false
    @State private var rules = FunctionKeyMode.rules(from: UserDefaults.standard.dictionary(
        forKey: DefaultsKey.functionKeyRules))

    var body: some View {
        let text = FunctionKeyStrings.localized(l10n.language)
        let appLabels = FeatureStrings.switcherAppRules(l10n.language)
        Form {
            Section {
                Toggle(text.enable, isOn: $enabled)
                    .onChange(of: enabled) { _, _ in service.syncWithPreferences() }
                if service.hasError {
                    Label(text.failure, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                AppBundleList(title: text.apps,
                              caption: text.description,
                              addTitle: appLabels.addButton,
                              removeLabel: appLabels.removeButton,
                              bundleIDs: Array(rules.keys),
                              reachesEveryApp: true, startsExpanded: true,
                              onAdd: { bundleID in
                                  guard rules[bundleID] == nil else { return }
                                  rules[bundleID] = .standard
                                  saveRules()
                              }, onRemove: { bundleID in
                                  rules.removeValue(forKey: bundleID)
                                  saveRules()
                              }) { bundleID in
                    Picker(text.title, selection: mode(for: bundleID)) {
                        Text(text.standard).tag(FunctionKeyMode.standard)
                        Text(text.media).tag(FunctionKeyMode.media)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .accessibilityLabel("\(InstalledApps.name(for: bundleID)), \(text.title)")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func mode(for bundleID: String) -> Binding<FunctionKeyMode> {
        Binding(get: { rules[bundleID] ?? .standard }, set: { newMode in
            guard rules[bundleID] != nil else { return }
            rules[bundleID] = newMode
            saveRules()
        })
    }

    private func saveRules() {
        UserDefaults.standard.set(rules.mapValues(\.rawValue), forKey: DefaultsKey.functionKeyRules)
        service.syncWithPreferences()
    }
}
