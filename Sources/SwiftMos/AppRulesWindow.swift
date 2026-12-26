import AppKit
import SwiftUI
import SwiftMosCore
import UniformTypeIdentifiers

@MainActor
final class AppRulesWindow {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let content = AppRulesView(model: model, onBrowse: { [weak self] in self?.browse() })
            let window = NSWindow(contentViewController: NSHostingController(rootView: content))
            window.title = "SwiftMos · 应用例外"
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 410, height: 270)
            window.setContentSize(NSSize(width: 460, height: 330))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func browse() {
        guard let window else { return }
        let picker = NSOpenPanel()
        picker.title = "选择应用"
        picker.prompt = "添加"
        picker.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        picker.allowedContentTypes = [.application]
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        picker.beginSheetModal(for: window) { [weak self, weak picker] response in
            guard response == .OK, let picker, let self else { return }
            let selected = picker.urls.compactMap { url -> AppRule? in
                guard let bundle = Bundle(url: url), let identifier = bundle.bundleIdentifier else { return nil }
                let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? url.deletingPathExtension().lastPathComponent
                return AppRule(bundleIdentifier: identifier, name: name)
            }
            add(selected, to: self.model)
        }
    }
}

private struct AppRulesView: View {
    @ObservedObject var model: AppModel
    let onBrowse: () -> Void
    @State private var runningApps: [AppRule] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("应用规则", selection: Binding(
                get: { model.config.exceptionMode },
                set: { model.set(\.exceptionMode, to: $0) }
            )) {
                ForEach(ExceptionMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(model.config.exceptionMode == .blacklist
                 ? "勾选的功能在该应用中停用。"
                 : "仅在列表中的应用启用勾选的功能。")
                .font(.callout)
                .foregroundStyle(.secondary)

            if model.config.rules.isEmpty {
                Text("还没有应用")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(model.config.rules) { rule in
                            ruleRow(rule)
                            Divider()
                        }
                    }
                }
            }

            HStack {
                Menu("添加运行中的应用") {
                    if availableApps.isEmpty {
                        Text("没有可添加的应用")
                    }
                    ForEach(availableApps) { app in
                        Button(app.name) { add([app], to: model) }
                    }
                }
                .fixedSize()
                Button("浏览应用…", action: onBrowse)
                Spacer()
            }
        }
        .padding(16)
        .frame(minWidth: 410, minHeight: 270)
        .onAppear(perform: refreshRunningApps)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in
            refreshRunningApps()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in
            refreshRunningApps()
        }
    }

    private var availableApps: [AppRule] {
        let selected = Set(model.config.rules.map(\.bundleIdentifier))
        return runningApps.filter { !selected.contains($0.bundleIdentifier) }
    }

    private func refreshRunningApps() {
        var seen: Set<String> = [ScrollConfiguration.bundleIdentifier]
        runningApps = NSWorkspace.shared.runningApplications.compactMap { app in
            guard !app.isTerminated, app.activationPolicy == .regular,
                  let id = app.bundleIdentifier, let name = app.localizedName,
                  seen.insert(id).inserted else { return nil }
            return AppRule(bundleIdentifier: id, name: name)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func ruleRow(_ rule: AppRule) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "app")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.name).lineLimit(1)
                Text(rule.bundleIdentifier)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Toggle("平滑", isOn: ruleBinding(rule, \.smooth))
                .accessibilityLabel("\(rule.name) 平滑")
            Toggle("反转", isOn: ruleBinding(rule, \.reverse))
                .accessibilityLabel("\(rule.name) 反转")
            Button {
                model.set(\.rules, to: model.config.rules.filter { $0.id != rule.id })
            } label: {
                Image(systemName: "minus.circle")
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("移除 \(rule.name)")
            .accessibilityLabel("移除 \(rule.name)")
        }
        .toggleStyle(.checkbox)
        .controlSize(.small)
        .padding(.vertical, 6)
    }

    private func ruleBinding(_ rule: AppRule, _ keyPath: WritableKeyPath<AppRule, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.config.rules.first { $0.id == rule.id }?[keyPath: keyPath] ?? false },
            set: { value in
                var rules = model.config.rules
                guard let index = rules.firstIndex(where: { $0.id == rule.id }) else { return }
                rules[index][keyPath: keyPath] = value
                model.set(\.rules, to: rules)
            }
        )
    }
}

@MainActor
private func add(_ apps: [AppRule], to model: AppModel) {
    var rules = model.config.rules
    var identifiers = Set(rules.map(\.bundleIdentifier))
    rules.append(contentsOf: apps.filter { identifiers.insert($0.bundleIdentifier).inserted })
    rules.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    model.set(\.rules, to: rules)
}
