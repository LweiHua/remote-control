import SwiftUI

/// On-screen gamepad: two sticks, a D-pad, face buttons, shoulders and triggers mapped to a
/// virtual Xbox controller on the host (`rc_send_gamepad_state`, slot 0). Every control is a
/// plain SwiftUI gesture so several fingers can hold buttons and move sticks at the same time.
struct VirtualGamepadView: View {
    let onClose: () -> Void

    @State private var buttons: UInt16 = 0
    @State private var lx: Double = 0
    @State private var ly: Double = 0
    @State private var rx: Double = 0
    @State private var ry: Double = 0
    @State private var lt: Double = 0
    @State private var rt: Double = 0

    var body: some View {
        ZStack {
            // Swallow every touch so fingers on empty areas do not reach the remote desktop.
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in })

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                controls
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .onDisappear { releaseAll() }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                RcBridge.shared.installGamepadDriver()
            } label: {
                Label("安装手柄驱动", systemImage: "gamecontroller")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white.opacity(0.16)))
            }
            .buttonStyle(.plain)
            Spacer()
            Button(action: onClose) {
                Label("关闭手柄", systemImage: "xmark")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white.opacity(0.20)))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
    }

    private var controls: some View {
        VStack(spacing: 14) {
            // Shoulders and triggers, system buttons in the middle.
            HStack(spacing: 8) {
                PadHold(text: "LT", width: 54, height: 36, fontSize: 13) { setTrigger(0, $0) }
                PadHold(text: "LB", width: 54, height: 36, fontSize: 13) { setButton(PadBit.lb, $0) }
                Spacer(minLength: 4)
                PadHold(text: "Back", width: 50, height: 32, fontSize: 11) { setButton(PadBit.back, $0) }
                PadHold(text: "Guide", width: 50, height: 32, fontSize: 11) { setButton(PadBit.guide, $0) }
                PadHold(text: "Start", width: 50, height: 32, fontSize: 11) { setButton(PadBit.start, $0) }
                Spacer(minLength: 4)
                PadHold(text: "RB", width: 54, height: 36, fontSize: 13) { setButton(PadBit.rb, $0) }
                PadHold(text: "RT", width: 54, height: 36, fontSize: 13) { setTrigger(1, $0) }
            }
            HStack(alignment: .bottom, spacing: 16) {
                VirtualStick { x, y in
                    lx = x
                    ly = y
                    send()
                }
                .frame(width: 128, height: 128)
                DPad { setButton($0, $1) }
                Spacer(minLength: 0)
                VirtualStick { x, y in
                    rx = x
                    ry = y
                    send()
                }
                .frame(width: 128, height: 128)
                FaceButtons { setButton($0, $1) }
            }
        }
    }

    private func setButton(_ bit: UInt16, _ down: Bool) {
        if down { buttons |= bit } else { buttons &= ~bit }
        send()
    }

    private func setTrigger(_ side: Int, _ down: Bool) {
        if side == 0 { lt = down ? 1 : 0 } else { rt = down ? 1 : 0 }
        send()
    }

    private func send() {
        RcBridge.shared.gamepadState(
            slot: 0,
            activeMask: 1,
            buttons: Int(buttons),
            lt: Int((lt * 255).rounded()),
            rt: Int((rt * 255).rounded()),
            lx: Int((lx * 32767).rounded()),
            ly: Int((ly * 32767).rounded()),
            rx: Int((rx * 32767).rounded()),
            ry: Int((ry * 32767).rounded())
        )
    }

    /// Unplugs the virtual pad on the host and clears every control.
    private func releaseAll() {
        buttons = 0
        lx = 0
        ly = 0
        rx = 0
        ry = 0
        lt = 0
        rt = 0
        RcBridge.shared.gamepadState(
            slot: 0, activeMask: 0, buttons: 0, lt: 0, rt: 0, lx: 0, ly: 0, rx: 0, ry: 0
        )
    }
}

/// XInput button bits (same as `GP_*` in rc-proto).
private enum PadBit {
    static let dpadUp: UInt16 = 0x0001
    static let dpadDown: UInt16 = 0x0002
    static let dpadLeft: UInt16 = 0x0004
    static let dpadRight: UInt16 = 0x0008
    static let start: UInt16 = 0x0010
    static let back: UInt16 = 0x0020
    static let lb: UInt16 = 0x0100
    static let rb: UInt16 = 0x0200
    static let guide: UInt16 = 0x0400
    static let a: UInt16 = 0x1000
    static let b: UInt16 = 0x2000
    static let x: UInt16 = 0x4000
    static let y: UInt16 = 0x8000
}

/// A flingable analog stick reporting normalized `-1...1` values, Y up positive (XInput's
/// convention), with a small dead zone.
private struct VirtualStick: View {
    let onChange: (Double, Double) -> Void

    @State private var knob = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let radius = side / 2
            let travel = radius * 0.62
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 1.5))
                Circle()
                    .fill(Color.white.opacity(0.38))
                    .frame(width: radius * 0.92, height: radius * 0.92)
                    .offset(knob)
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        var dx = (value.location.x - geo.size.width / 2) / travel
                        var dy = (value.location.y - geo.size.height / 2) / travel
                        let len = hypot(dx, dy)
                        if len > 1 {
                            dx /= len
                            dy /= len
                        }
                        knob = CGSize(width: dx * travel, height: dy * travel)
                        if len < 0.08 {
                            onChange(0, 0)
                        } else {
                            // Screen Y grows downward; XInput's Y is up positive.
                            onChange(Double(dx), Double(-dy))
                        }
                    }
                    .onEnded { _ in
                        knob = .zero
                        onChange(0, 0)
                    }
            )
        }
    }
}

/// A pill button held for as long as a finger touches it.
private struct PadHold: View {
    let text: String
    let width: CGFloat
    let height: CGFloat
    let fontSize: CGFloat
    var tint: Color? = nil
    let onHold: (Bool) -> Void

    @State private var pressed = false

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: width, height: height)
            .background(
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .fill((tint ?? Color.white).opacity(pressed ? 0.60 : 0.22))
            )
            .overlay(
                RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !pressed {
                            pressed = true
                            onHold(true)
                        }
                    }
                    .onEnded { _ in
                        if pressed {
                            pressed = false
                            onHold(false)
                        }
                    }
            )
            .accessibilityLabel(text)
    }
}

private struct DPad: View {
    let onBit: (UInt16, Bool) -> Void

    var body: some View {
        VStack(spacing: 4) {
            PadHold(text: "▲", width: 46, height: 36, fontSize: 13) { onBit(PadBit.dpadUp, $0) }
            HStack(spacing: 4) {
                PadHold(text: "◀", width: 46, height: 36, fontSize: 13) { onBit(PadBit.dpadLeft, $0) }
                PadHold(text: "▶", width: 46, height: 36, fontSize: 13) { onBit(PadBit.dpadRight, $0) }
            }
            PadHold(text: "▼", width: 46, height: 36, fontSize: 13) { onBit(PadBit.dpadDown, $0) }
        }
    }
}

private struct FaceButtons: View {
    let onBit: (UInt16, Bool) -> Void

    var body: some View {
        VStack(spacing: 6) {
            PadHold(text: "Y", width: 54, height: 54, fontSize: 18,
                    tint: Color(red: 0.96, green: 0.80, blue: 0.22)) { onBit(PadBit.y, $0) }
            HStack(spacing: 6) {
                PadHold(text: "X", width: 54, height: 54, fontSize: 18,
                        tint: Color(red: 0.32, green: 0.62, blue: 0.96)) { onBit(PadBit.x, $0) }
                PadHold(text: "B", width: 54, height: 54, fontSize: 18,
                        tint: Color(red: 0.94, green: 0.38, blue: 0.38)) { onBit(PadBit.b, $0) }
            }
            PadHold(text: "A", width: 54, height: 54, fontSize: 18,
                    tint: Color(red: 0.38, green: 0.80, blue: 0.46)) { onBit(PadBit.a, $0) }
        }
    }
}
