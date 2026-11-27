import SwiftUI

// "Edit layout" (Bedrock's Customize controls): drag any control, pinch or slide to resize, set its opacity, Reset,
// Done. Drawn over the paused game; nothing reaches the game while it's open (`TouchOverlayModel.captures`).

struct TouchLayoutEditor: View {
    @Bindable var model: TouchOverlayModel
    let size: CGSize
    let quickMenu: () -> Void
    let glyph: (TouchControl) -> OverlayGlyph

    var body: some View {
        let shown = model.editableControls
        let f = model.frames(in: size)
        let clashes = TouchLayout.overlapping(f, shown: shown)
        let safe = TouchLayout.safeArea(size: size, insets: model.insets)
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.5)
                .contentShape(Rectangle())
                .onTapGesture { model.selected = nil }
                .accessibilityHidden(true)
            Rectangle()
                .strokeBorder(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: safe.width, height: safe.height)
                .position(x: safe.midX, y: safe.midY)
                .allowsHitTesting(false)
            ForEach(shown, id: \.self) { c in
                if let r = f[c] {
                    EditableControl(
                        model: model, control: c, frame: r, size: size, glyph: glyph(c),
                        clash: clashes.contains(c), selected: model.selected == c)
                }
            }
            toolbar(clashes: !clashes.isEmpty)
                .frame(maxWidth: min(560, safe.width))
                .position(x: size.width / 2, y: safe.minY + (model.selected == nil ? 24 : 52))
        }
        .frame(width: size.width, height: size.height)
    }

    private func toolbar(clashes: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(verbatim: model.selected?.title ?? String(localized: "Drag a control to move it"))
                    .font(.cofre(.chip)).foregroundStyle(Color.cofre.ink).lineLimit(1)
                if clashes {
                    Text("Overlapping").font(.cofre(.chip)).foregroundStyle(Color.cofre.danger)
                }
                Spacer(minLength: 4)
                chip("Quick menu", action: quickMenu)
                chip("Reset") { model.resetLayout() }
                chip("Done", accent: true) { model.finishEditing(save: true) }
            }
            if let c = model.selected {
                HStack(spacing: 10) {
                    slider("Size", value: model.draft[c]?.scale ?? 1, in: ControlPlacement.scales) {
                        model.setScale(c, $0, in: size)
                    }
                    slider("Opacity", value: model.draft[c]?.opacity ?? 1, in: ControlPlacement.opacities) {
                        model.setOpacity(c, $0 >= 0.995 ? nil : $0, in: size)
                    }
                }
            }
        }
        .padding(8)
        .background(Color.black.opacity(0.75))
        .overlay { Rectangle().strokeBorder(Color.white.opacity(0.4), lineWidth: 2) }
    }

    private func chip(_ title: LocalizedStringKey, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.cofre(.chip)).foregroundStyle(accent ? Color.black : Color.cofre.ink)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(accent ? Color.cofre.accent : Color.white.opacity(0.12))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func slider(
        _ title: LocalizedStringKey, value: Double, in range: ClosedRange<Double>, set: @escaping (Double) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.cofre(.label)).foregroundStyle(Color.cofre.muted)
            Slider(value: Binding(get: { value }, set: set), in: range).tint(Color.cofre.accent)
            Text(verbatim: "\(Int((value * 100).rounded()))%").font(.cofre(.label)).foregroundStyle(Color.cofre.ink)
                .frame(width: 40, alignment: .trailing)
        }
    }
}

/// One control in the editor: drag moves it (snapped to the grid, kept in the safe area), pinch resizes it.
private struct EditableControl: View {
    @Bindable var model: TouchOverlayModel
    let control: TouchControl, frame: CGRect, size: CGSize, glyph: OverlayGlyph
    let clash: Bool, selected: Bool
    @State private var start: CGPoint?
    @State private var startScale: Double?

    var body: some View {
        let hit = TouchLayout.hitRect(frame)
        Group {
            if control == .stick {
                StickView(size: frame.width)
            } else {
                OverlayButton(glyph: glyph, size: frame.width, on: selected)
            }
        }
        .opacity(model.controlOpacity(control))
        .overlay {
            Rectangle()
                .strokeBorder(
                    clash ? Color.cofre.danger : selected ? Color.cofre.accent : Color.white.opacity(0.6),
                    style: StrokeStyle(lineWidth: 2, dash: selected ? [] : [5, 3])
                )
                .padding(-4)
        }
        .frame(width: hit.width, height: hit.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("cofreOverlay"))
                .onChanged { v in
                    model.selected = control
                    let origin = start ?? CGPoint(x: frame.midX, y: frame.midY)
                    if start == nil { start = origin }
                    model.moveControl(
                        control, center: CGPoint(x: origin.x + v.translation.width, y: origin.y + v.translation.height),
                        in: size)
                }
                .onEnded { _ in start = nil }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in
                    model.selected = control
                    let base = startScale ?? (model.draft[control]?.scale ?? 1)
                    if startScale == nil { startScale = base }
                    model.setScale(control, base * v.magnification, in: size)
                }
                .onEnded { _ in startScale = nil }
        )
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: control.title))
        .accessibilityHint(Text("Drag to move. Pinch to resize."))
        .position(x: hit.midX, y: hit.midY)
    }
}
