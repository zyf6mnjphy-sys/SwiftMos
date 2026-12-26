import SwiftUI
import SwiftMosCore

struct MenuBarView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: AppModel
    let onBackToHub: (() -> Void)?
    let onEditRules: () -> Void
    let onRequestAccessibility: () -> Void
    let onOpenAccessibilitySettings: () -> Void
    let onQuit: () -> Void

    private var accent: Color {
        colorScheme == .dark
            ? Color(red: 0.35, green: 0.79, blue: 0.73)
            : Color(red: 0.06, green: 0.53, blue: 0.49)
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            if model.runtime.legacyConflict {
                banner("检测到原版 Mos 正在运行，可能导致滚轮双重反转", symbol: "exclamationmark.triangle.fill",
                       action: "退出原 Mos", perform: model.quitLegacyMos)
            }
            if !model.runtime.hasPermission {
                banner(model.permissionAction == .settings ? "列表中没有？将访达中选中的 SwiftMos 拖入辅助功能" : "授权后启用滚轮处理",
                       symbol: "hand.raised.fill") {
                    if model.permissionAction == .settings {
                        Button("打开系统设置", action: onOpenAccessibilitySettings)
                    } else {
                        Button("去授权", action: onRequestAccessibility)
                    }
                }
            }
            primaryControls
            physicsControls
            exceptionRules
            footer
            if let message = model.message {
                banner(message, symbol: "exclamationmark.circle.fill", action: "关闭", perform: model.dismissMessage)
            }
        }
        .padding(12)
        .font(.system(size: 12))
        .tint(accent)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let onBackToHub {
                Button(action: onBackToHub) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("返回 ToolHub")
                .accessibilityLabel("返回 ToolHub")
            }
            Image(systemName: "computermouse.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent)
                .accessibilityHidden(true)
            Text("SwiftMos")
                .font(.system(size: 16, weight: .semibold))
            HStack(spacing: 4) {
                Circle().fill(statusColor).frame(width: 5, height: 5)
                    .accessibilityHidden(true)
                Text(model.statusLabel)
            }
            .font(.system(size: 10, weight: .medium))
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.14), in: Capsule())
            Spacer(minLength: 0)
            iconButton(model.launchAtLogin ? "clock.badge.checkmark" : "clock", label: model.launchAtLogin ? "关闭开机自启" : "开启开机自启") {
                model.setLaunchAtLogin(!model.launchAtLogin)
            }
            iconButton("arrow.down.circle", label: "检查更新…") { MacUpdater.shared.check() }
            iconButton("power", label: "退出 SwiftMos", action: onQuit)
        }
        .lineLimit(1)
        .frame(minHeight: 25)
    }

    private var statusColor: Color {
        if !model.runtime.hasPermission { return .orange }
        return model.runtime.tapActive ? .green : .gray
    }

    private var primaryControls: some View {
        VStack(spacing: 6) {
            switchRow("平滑滚动", symbol: "waveform.path", isOn: binding(\.smooth))
            Divider()
            switchRow("反转鼠标滚轮", subtitle: "保持触控板自然滚动", symbol: "arrow.up.arrow.down",
                      isOn: binding(\.reverse))
        }
        .padding(9)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }

    private func switchRow(_ title: String, subtitle: String? = nil, symbol: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(accent)
                .frame(width: 17)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(.medium)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .frame(minHeight: 21)
    }

    private var physicsControls: some View {
        VStack(spacing: 5) {
            let step = Binding(
                get: { Double(model.config.step) },
                set: { model.set(\.step, to: Int($0.rounded())) }
            )
            let stepRange = ScrollConfiguration.stepRange
            slider("步长", value: step, in: Double(stepRange.lowerBound)...Double(stepRange.upperBound),
                   reading: "\(model.config.step) px")
            slider("速度", value: binding(\.speed), in: ScrollConfiguration.speedRange,
                   reading: String(format: "%.1f×", model.config.speed))
            slider("惯性", value: binding(\.duration), in: ScrollConfiguration.durationRange,
                   reading: String(format: "%.1f", model.config.duration))
            Divider().padding(.vertical, 2)
            HStack(spacing: 10) {
                Toggle("高精度模式", isOn: binding(\.precision))
                Divider().frame(height: 12)
                Toggle(horizontalTitle, isOn: horizontalEnabled)
                Spacer(minLength: 0)
                modifierMenu
            }
            .font(.system(size: 11))
            .toggleStyle(.checkbox)
            .controlSize(.small)
        }
        .padding(9)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }

    private func slider(
        _ title: String, value: Binding<Double>, in range: ClosedRange<Double>, reading: String
    ) -> some View {
        HStack(spacing: 7) {
            Text(title).frame(width: 29, alignment: .leading)
            Slider(value: value, in: range) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(reading)
            Text(reading)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 19)
    }

    private var modifierMenu: some View {
        Menu {
            modifierPicker("横向滚动", selection: binding(\.horizontalModifier))
            modifierPicker("按住加速", selection: binding(\.dashModifier))
            modifierPicker("暂时停用平滑", selection: binding(\.disableModifier))
        } label: {
            Image(systemName: "keyboard")
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
                .accessibilityLabel("滚轮修饰键")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("滚轮修饰键")
    }

    private func modifierPicker(_ title: String, selection: Binding<WheelModifier>) -> some View {
        Picker(title, selection: selection) {
            ForEach(WheelModifier.allCases) { modifier in
                Text(modifier.title).tag(modifier)
            }
        }
        .pickerStyle(.menu)
    }

    private var horizontalTitle: String {
        let modifier = model.config.horizontalModifier
        return "\(modifier == .none ? WheelModifier.shift.title : modifier.title) 横向滚动"
    }

    private var horizontalEnabled: Binding<Bool> {
        Binding(
            get: { model.config.horizontalModifier != .none },
            set: { model.set(\.horizontalModifier, to: $0 ? .shift : .none) }
        )
    }

    private var exceptionRules: some View {
        Button(action: onEditRules) {
            HStack(spacing: 8) {
                Image(systemName: "square.grid.2x2")
                    .foregroundStyle(accent)
                    .frame(width: 17)
                Text("应用例外").fontWeight(.medium)
                Spacer()
                Text("\(model.config.exceptionMode.title) · \(model.config.rules.count) 个应用")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Toggle("开机自启", isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
                .toggleStyle(.checkbox)
                .controlSize(.small)
            Spacer()
            Button(action: model.resetDefaults) {
                Text("重置默认")
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
        }
        .font(.system(size: 11))
        .padding(.horizontal, 2)
    }

    private func banner(_ text: String, symbol: String, action: String, perform: @escaping () -> Void) -> some View {
        banner(text, symbol: symbol) {
            Button(action, action: perform)
        }
    }

    private func banner<Actions: View>(_ text: String, symbol: String, @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 7, content: actions)
                .controlSize(.mini)
                .fixedSize()
        }
        .font(.system(size: 11))
        .padding(7)
        .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<ScrollConfiguration, Value>) -> Binding<Value> {
        Binding(get: { model.config[keyPath: keyPath] }, set: { model.set(keyPath, to: $0) })
    }
}

private extension WheelModifier {
    var title: String {
        switch self {
        case .none: "无"
        case .shift: "Shift"
        case .option: "Option"
        case .control: "Control"
        case .command: "Command"
        }
    }
}

extension ExceptionMode {
    var title: String {
        switch self {
        case .blacklist: "黑名单"
        case .whitelist: "白名单"
        }
    }
}
