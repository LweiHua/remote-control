import SwiftUI
import UIKit

/// Controls floating at the top of the remote screen: back to the hub, touch mode, zoom reset,
/// keyboard and the overflow menu (connection info, picture quality, relay route). Separate Liquid Glass controls on iOS 26 and later; one
/// material capsule with thin dividers before. The caller places it in a `GlassGroup`.
struct SessionToolbar: View {
    @ObservedObject var model: AppModel
    @ObservedObject var screen: ScreenController
    let keyBarOpen: Bool
    let dimmed: Bool
    let isStreaming: Bool
    let gamepadOpen: Bool
    let onTouch: () -> Void
    let onKeyboard: () -> Void
    let onGamepad: () -> Void

    @State private var showingOptions = false
    @State private var lockMouseAfterDismiss = false
    @State private var rotateAfterDismiss = false
    @State private var createDisplayAfterDismiss = false
    @State private var customFps = ""
    @State private var customMbps = ""
    @Namespace private var glassNamespace
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if supportsLiquidGlass {
                glassLayout
            } else {
                capsuleLayout
            }
        }
        // The controls have fixed 44 pt frames, so cap the glyph size at large text sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // Outside the cap: the options form follows the user's full text size.
        .sheet(isPresented: $showingOptions, onDismiss: optionsDismissed) {
            NavigationStack {
                optionsForm
                    .navigationTitle("更多选项")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showingOptions = false }
                        }
                    }
            }
            .modifier(AppAppearanceModifier())
        }
        .opacity(dimmed && !keyBarOpen ? 0.36 : 1)
        .scaleEffect(dimmed && !keyBarOpen && !reduceMotion ? 0.94 : 1)
        .animation(Theme.Motion.fade, value: dimmed)
    }

    // MARK: - Layouts

    /// iOS 26 and later: one glass shape per control, tinted keyboard button while the key
    /// bar is open. Keep the reset slot in place so pinching never shifts the hit targets.
    private var glassLayout: some View {
        HStack(spacing: Theme.Spacing.s) {
            backButton
                .overlay { borderIfNeeded(Circle()) }
                .floatingGlass(in: Circle(), interactive: true)
                .glassID("back", in: glassNamespace)

            touchModeButton
                .overlay { borderIfNeeded(Capsule()) }
                .floatingGlass(in: Capsule(), interactive: true)
                .glassID("touchMode", in: glassNamespace)

            zoomResetSlot

            keyboardButton
                .overlay { borderIfNeeded(Circle()) }
                .floatingGlass(in: Circle(), interactive: true, tint: keyboardTint)
                .glassID("keyboard", in: glassNamespace)

            gamepadButton
                .overlay { borderIfNeeded(Circle()) }
                .floatingGlass(in: Circle(), interactive: true, tint: gamepadTint)
                .glassID("gamepad", in: glassNamespace)

            moreMenu
                .overlay { borderIfNeeded(Circle()) }
                .floatingGlass(in: Circle(), interactive: true)
                .glassID("more", in: glassNamespace)
        }
        .foregroundStyle(.primary)
    }

    /// Before iOS 26: a single material capsule with thin dividers.
    private var capsuleLayout: some View {
        HStack(spacing: 2) {
            backButton
            divider
            touchModeButton
            divider
            zoomResetSlot
            divider
            keyboardButton
                .background(keyboardFallbackFill, in: Circle())
            divider
            gamepadButton
                .background(gamepadFallbackFill, in: Circle())
            divider
            moreMenu
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, Theme.Spacing.xs)
        .floatingGlass(in: Capsule())
    }

    @ViewBuilder
    private var zoomResetSlot: some View {
        if screen.zoomed {
            resetZoomButton
                .overlay { borderIfNeeded(Capsule()) }
                .floatingGlass(in: Capsule(), interactive: true)
                .glassID("resetZoom", in: glassNamespace)
        } else {
            Color.clear
                .frame(width: 58, height: Theme.Size.hit)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Controls

    private var backButton: some View {
        Button {
            onTouch()
            model.returnToHub()
        } label: {
            iconLabel(model.canCancelDisplaySwitch ? "取消切换显示器" : "返回桌面预览", systemImage: "chevron.left")
        }
        .buttonStyle(.plain)
        .accessibilityHint(model.canCancelDisplaySwitch ? "取消连接并返回电脑列表" : "保持连接，回到桌面预览和窗口列表")
    }

    private var touchModeButton: some View {
        Button(action: toggleTouchMode) {
            // Falls back to the symbol alone when a narrow window can't fit the mode name.
            ViewThatFits(in: .horizontal) {
                Label(touchModeName, systemImage: touchModeSymbol)
                    .labelStyle(.titleAndIcon)
                Label(touchModeName, systemImage: touchModeSymbol)
                    .labelStyle(.iconOnly)
            }
            .font(.subheadline)
            .padding(.horizontal, Theme.Spacing.m)
            .frame(minWidth: Theme.Size.hit, minHeight: Theme.Size.hit)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("触控模式")
        .accessibilityValue(touchModeName)
        .accessibilityHint(touchModeHint)
    }

    private var resetZoomButton: some View {
        ZoomResetControl(badge: screen.zoomBadge, action: resetZoom)
            .disabled(!screen.zoomed)
    }

    private var keyboardButton: some View {
        Button {
            onTouch()
            onKeyboard()
        } label: {
            iconLabel("键盘", systemImage: keyBarOpen ? "keyboard.chevron.compact.down" : "keyboard")
        }
        .buttonStyle(.plain)
        .disabled(!isStreaming)
        .accessibilityAddTraits(keyBarOpen ? .isSelected : [])
        .accessibilityHint(keyBarOpen ? "收起键盘栏" : "打开快捷键、文字输入和电脑键盘")
    }

    private var gamepadButton: some View {
        Button {
            onTouch()
            onGamepad()
        } label: {
            iconLabel("手柄", systemImage: gamepadOpen ? "gamecontroller.fill" : "gamecontroller")
        }
        .buttonStyle(.plain)
        .disabled(!isStreaming)
        .accessibilityAddTraits(gamepadOpen ? .isSelected : [])
        .accessibilityHint(gamepadOpen ? "收起虚拟手柄" : "打开屏幕虚拟手柄控制电脑游戏")
    }

    private var moreMenu: some View {
        Button {
            onTouch()
            model.setSessionSheetPresented(true)
            showingOptions = true
        } label: {
            iconLabel("更多选项", systemImage: "ellipsis")
        }
        .buttonStyle(.plain)
        .accessibilityHint("连接信息、显示器、画质、声音和断开连接")
    }

    private var optionsForm: some View {
        Form {
            Section {
                HStack {
                    Text(headerTitle)
                    if model.privacyScreen {
                        Spacer()
                        Label(model.tr("隐私屏", "Privacy"), systemImage: "eye.slash.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                if let w = model.activeWindow {
                    let sub = RunningWindowItem.cleanSubtitle(title: w.title, appName: w.appName)
                    if !sub.isEmpty { Text(sub) }
                }
                SessionOptionsReadout(streamSize: model.streamSize, telemetry: model.telemetry)
            }
            if model.phase == .connected || model.hasNoDisplay {
                SessionMonitorSection(model: model, onSelect: hideOptions, onCreate: createDisplay)
            }
            SessionPictureInPictureSection(model: model, onAction: hideOptions)
            Section {
                qualityPicker("分辨率", options: QualityPrefs.resOptions, value: resBinding)
                qualityPicker("帧率", options: fpsPickerOptions, value: fpsBinding)
                qualityPicker("码率上限", options: mbpsPickerOptions, value: mbpsBinding)
                Toggle("文字清晰（4:4:4）", isOn: sharpBinding)
                HStack {
                    Text("自定义帧率")
                    Spacer()
                    TextField("30–500", text: $customFps)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72)
                    Text("fps").foregroundStyle(.secondary)
                    Button("应用") { applyCustomFps() }
                        .disabled(customFpsValue == nil)
                }
                HStack {
                    Text("自定义码率")
                    Spacer()
                    TextField("10–500", text: $customMbps)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72)
                    Text("Mbps").foregroundStyle(.secondary)
                    Button("应用") { applyCustomMbps() }
                        .disabled(customMbpsValue == nil)
                }
            } header: {
                Text("画质")
            } footer: {
                Text("帧率 30–500 fps、码率 10–500 Mbps 可任意自定义；即使电脑屏幕只有 60 Hz 也允许配置更高帧率。文字清晰（4:4:4）需要电脑的硬件编码器和本机解码器都支持 HEVC 4:4:4，不支持时会退回普通色彩。")
            }
            if isStreaming {
                Section {
                    Button {
                        hideOptions()
                        onKeyboard()
                    } label: {
                        Label("虚拟键盘", systemImage: "keyboard")
                    }
                    Toggle("虚拟手柄", isOn: gamepadBinding)
                    Button {
                        RcBridge.shared.installGamepadDriver()
                    } label: {
                        Label("安装手柄驱动", systemImage: "gamecontroller")
                    }
                } header: {
                    Text("输入")
                } footer: {
                    Text("虚拟键盘打开快捷键、文字输入和电脑全键盘；虚拟手柄把屏幕上的摇杆和按键作为 Xbox 手柄发给电脑，首次使用需在电脑上安装 ViGEmBus 驱动。")
                }
            }
            if UIDevice.current.userInterfaceIdiom == .pad, isStreaming {
                Section {
                    Button {
                        lockMouseAfterDismiss = true
                        hideOptions()
                    } label: {
                        Label(model.tr("锁定外接鼠标", "Lock External Mouse"), systemImage: "computermouse")
                    }
                } footer: {
                    Text(model.tr("发送相对位移，不受屏幕边缘限制。按 Esc 或轻点解锁按钮退出。", "Send relative movement without screen edges. Press Esc or tap Unlock Mouse to exit."))
                }
            }
            if model.phase == .connected {
                SessionAudioSection(model: model)
                SessionClipboardSection(model: model)
            }
            Section {
                if showRouteOption {
                    Toggle("只走中转", isOn: relayOnlyBinding)
                }
                Toggle("显示帧率与延迟", isOn: statsHudBinding)
                Button {
                    rotateAfterDismiss = true
                    showingOptions = false
                } label: {
                    Label("切换横竖屏", systemImage: "rotate.right")
                }
            }
            Button(role: .destructive, action: disconnect) {
                Label("断开连接", systemImage: "xmark.circle")
            }
        }
    }

    /// An icon-only label in a 44 pt circle that keeps its text for VoiceOver.
    private func iconLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .labelStyle(.iconOnly)
            .font(.body)
            .frame(width: Theme.Size.hit, height: Theme.Size.hit)
            .contentShape(Circle())
    }

    /// Visible edge for custom glass controls when Show Borders / Button Shapes is on.
    @ViewBuilder
    private func borderIfNeeded<S: InsettableShape>(_ shape: S) -> some View {
        if showButtonShapes {
            shape.strokeBorder(Color.primary.opacity(0.6), lineWidth: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.18))
            .frame(width: 0.5, height: 20)
            .accessibilityHidden(true)
    }

    // MARK: - State

    private var touchModeName: String {
        model.touchMode == .trackpad ? "触控板" : "直触"
    }

    private var touchModeSymbol: String {
        model.touchMode == .trackpad ? "rectangle.and.hand.point.up.left" : "hand.point.up.left"
    }

    private var touchModeHint: String {
        model.touchMode == .trackpad ? "轻点切换为直触" : "轻点切换为触控板"
    }

    /// Accent glass on the keyboard button while the key bar is open: the one tinted control.
    private var keyboardTint: Color? {
        keyBarOpen ? Color.accentColor : nil
    }

    /// The same open-state signal for the pre-iOS 26 capsule, as a fill inside the material.
    private var keyboardFallbackFill: Color {
        keyBarOpen ? Theme.Colors.onGlassActive : Color.clear
    }

    /// Accent glass on the gamepad button while the on-screen gamepad is open.
    private var gamepadTint: Color? {
        gamepadOpen ? Color.accentColor : nil
    }

    private var gamepadFallbackFill: Color {
        gamepadOpen ? Theme.Colors.onGlassActive : Color.clear
    }

    /// "电脑名 · 主屏 1", or the focused window's app instead of the computer.
    private var headerTitle: String {
        let monitor = model.monitors.first(where: { $0.index == model.currentMonitor })?.title ?? "主屏 1"
        if let w = model.activeWindow {
            return "\(w.displayApp) · \(monitor)"
        }
        return "\(model.activeDevice?.displayName ?? "电脑") · \(monitor)"
    }

    /// The relay switch only matters when a self-hosted relay exists.
    private var showRouteOption: Bool {
        model.ownRelayCount > 0 || model.activeDevice?.hasSelfHostedRelay == true
    }

    private func qualityPicker(_ title: String, options: [QualityPrefs.Option], value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(options) { option in
                Text(option.label).tag(option.value)
            }
        }
        .pickerStyle(.menu)
    }

    /// Presets plus the active custom value (so the menu still shows it after an edit).
    private var fpsPickerOptions: [QualityPrefs.Option] {
        var options = QualityPrefs.fpsOptions
        let value = model.quality.fpsPreset
        if value != 0 && !options.contains(where: { $0.value == value }) {
            options.insert(QualityPrefs.Option(value: value, label: "\(value) fps"), at: 1)
        }
        return options
    }

    private var mbpsPickerOptions: [QualityPrefs.Option] {
        var options = QualityPrefs.mbpsOptions
        let value = model.quality.mbpsPreset
        if value != 0 && !options.contains(where: { $0.value == value }) {
            options.insert(QualityPrefs.Option(value: value, label: "\(value)M"), at: 1)
        }
        return options
    }

    private var customFpsValue: Int? {
        guard let v = Int(customFps), (QualityPrefs.minFps...QualityPrefs.maxFps).contains(v) else { return nil }
        return v
    }

    private var customMbpsValue: Int? {
        guard let v = Int(customMbps), (QualityPrefs.minMbps...QualityPrefs.maxMbps).contains(v) else { return nil }
        return v
    }

    private func applyCustomFps() {
        guard let v = customFpsValue else { return }
        onTouch()
        var q = model.quality
        q.fpsPreset = v
        model.setQuality(q)
        customFps = ""
    }

    private func applyCustomMbps() {
        guard let v = customMbpsValue else { return }
        onTouch()
        var q = model.quality
        q.mbpsPreset = v
        model.setQuality(q)
        customMbps = ""
    }

    private var resBinding: Binding<Int> {
        Binding(get: { model.quality.resPreset }, set: { v in
            onTouch()
            var q = model.quality
            q.resPreset = v
            model.setQuality(q)
        })
    }

    private var fpsBinding: Binding<Int> {
        Binding(get: { model.quality.fpsPreset }, set: { v in
            onTouch()
            var q = model.quality
            q.fpsPreset = v
            model.setQuality(q)
        })
    }

    private var mbpsBinding: Binding<Int> {
        Binding(get: { model.quality.mbpsPreset }, set: { v in
            onTouch()
            var q = model.quality
            q.mbpsPreset = v
            model.setQuality(q)
        })
    }

    private var sharpBinding: Binding<Bool> {
        Binding(get: { model.quality.sharp }, set: { v in
            onTouch()
            var q = model.quality
            q.sharp = v
            model.setQuality(q)
        })
    }

    private var gamepadBinding: Binding<Bool> {
        Binding(get: { gamepadOpen }, set: { v in
            onTouch()
            if v != gamepadOpen { onGamepad() }
        })
    }

    private var relayOnlyBinding: Binding<Bool> {
        Binding(get: { model.relayOnly }, set: {
            onTouch()
            model.setRelayOnly($0)
        })
    }

    private var statsHudBinding: Binding<Bool> {
        Binding(get: { model.showStatsHud }, set: {
            onTouch()
            model.setShowStatsHud($0)
        })
    }

    // MARK: - Actions

    private func disconnect() {
        model.disconnect()
    }

    private func hideOptions() {
        onTouch()
        showingOptions = false
    }

    private func createDisplay() {
        createDisplayAfterDismiss = true
        hideOptions()
    }

    private func optionsDismissed() {
        let rotate = rotateAfterDismiss
        let create = createDisplayAfterDismiss
        let lockMouse = lockMouseAfterDismiss
        rotateAfterDismiss = false
        createDisplayAfterDismiss = false
        lockMouseAfterDismiss = false
        guard model.layer == .fullscreen else { return }
        model.setSessionSheetPresented(false)
        if create && !model.createVirtualDisplayOpen { model.openCreateVirtualDisplay() }
        if lockMouse {
            onTouch()
            DispatchQueue.main.async { screen.startMouseLock() }
        }
        guard rotate else { return }
        onTouch()
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        model.toggleOrientation(in: scene)
    }

    private func toggleTouchMode() {
        onTouch()
        model.setTouchMode(model.touchMode == .trackpad ? .direct : .trackpad)
    }

    private func resetZoom() {
        onTouch()
        screen.resetZoom()
    }
}

private struct ZoomResetControl: View {
    @ObservedObject var badge: ZoomBadgeState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(String(format: "%.1f×", Double(badge.scale)))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(Color.accentColor)
                .frame(width: 58, height: Theme.Size.hit)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("恢复原大小")
        .accessibilityValue(String(format: "%.1f 倍", Double(badge.scale)))
        .accessibilityHint("把放大的画面还原为 1 倍")
    }
}

/// Keep frequent statistics updates local to this row so open quality pickers stay stable.
private struct SessionOptionsReadout: View {
    let streamSize: CGSize
    @ObservedObject var telemetry: SessionTelemetry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(Int(streamSize.width))×\(Int(streamSize.height))")
            Text(metricsLine)
        }
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .animation(nil, value: metricsLine)
        .animation(nil, value: streamSize)
    }

    private var metricsLine: String {
        let stats = telemetry.stats
        var parts = ["\(stats.fps)\u{00A0}fps", "\(stats.rttMs)\u{00A0}ms"]
        if !stats.pathLabel.isEmpty { parts.append(stats.pathLabel) }
        return parts.joined(separator: " · ")
    }
}
