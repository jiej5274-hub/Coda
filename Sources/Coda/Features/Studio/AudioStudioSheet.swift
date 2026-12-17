import SwiftUI

enum AudioStudioTab: String, CaseIterable, Identifiable {
    case effects = "专业音效"

    var id: String { rawValue }
}

/// Native, lightweight secondary panel for Professional Audio FX.
/// Matches Coda's visual design system on macOS, iPadOS, and iPhone.
struct AudioStudioSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var studio = AudioStudioManager.shared
    @EnvironmentObject private var player: PlayerService

    private var sheetSurface: Color {
        colorScheme == .dark ? Color(red: 0.11, green: 0.11, blue: 0.13) : Color(red: 0.96, green: 0.96, blue: 0.98)
    }

    private var cardSurface: Color {
        colorScheme == .dark ? Color.white.opacity(0.075) : Color.white
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
    }

    @State private var selectedCategory: AudioEffectCategory = .appleMaster
    @State private var showSavePresetAlert = false
    @State private var newPresetName = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.section) {
                        effectsContent
                    }
                    .padding(Theme.Spacing.component)
                }
                .scrollContentBackground(.hidden)
            }
            .background(sheetSurface.ignoresSafeArea())
            .navigationTitle("专业音效")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .preferredColorScheme(colorScheme)
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 620, minHeight: 560, idealHeight: 680)
        #endif
        .alert("保存自定义音效预设", isPresented: $showSavePresetAlert) {
            TextField("预设名称", text: $newPresetName)
            Button("取消", role: .cancel) { newPresetName = "" }
            Button("保存") {
                _ = studio.saveCurrentAsCustomPreset(name: newPresetName)
                newPresetName = ""
            }
        }
    }

    // MARK: - Tab 1: Professional Audio FX

    private var effectsContent: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.section) {
            // Master Toggle Card
            studioCard {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("专业音效引擎")
                            .font(Theme.Typography.cardTitle)
                        Text(studio.fxEnabled ? "实时本地 DSP 处理中 · 零网络依赖" : "当前直通原声播放 · 零额外 CPU / 耗电")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $studio.fxEnabled)
                        .labelsHidden()
                        .tint(Theme.accent)
                }
            }

            // Preset Categories & Grid
            VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                HStack {
                    Text("音效预设")
                        .font(Theme.Typography.cardTitle)
                    Spacer()
                    Button("恢复原声") {
                        studio.resetEffectsToFlat()
                    }
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(AudioEffectCategory.allCases) { category in
                            Button {
                                selectedCategory = category
                            } label: {
                                Label(category.rawValue, systemImage: category.systemImage)
                                    .font(Theme.Typography.caption.weight(.medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        selectedCategory == category ? Theme.accent : Color.primary.opacity(0.07),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(selectedCategory == category ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                let presets = studio.allPresets.filter { $0.category == selectedCategory }
                if presets.isEmpty {
                    Text("暂无自定义预设，调节下方均衡器后点击「保存为预设」即可添加。")
                        .font(Theme.Typography.secondary)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 12)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(presets) { preset in
                            let isSelected = studio.selectedPresetID == preset.id && (studio.fxEnabled || preset.id == AudioEffectPreset.flat.id)
                            Button {
                                studio.selectPreset(preset)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(preset.name)
                                            .font(Theme.Typography.trackTitle)
                                            .foregroundStyle(isSelected ? Theme.accent : .primary)
                                            .lineLimit(1)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 13))
                                                .foregroundStyle(Theme.accent)
                                        }
                                    }
                                    Text(preset.summary)
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: Theme.Radius.large)
                                        .fill(isSelected ? Theme.accent.opacity(0.12) : Color.primary.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: Theme.Radius.large)
                                        .stroke(isSelected ? Theme.accent.opacity(0.55) : Color.clear, lineWidth: 1.2)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if !preset.isBuiltIn {
                                    Button(role: .destructive) {
                                        studio.deleteCustomPreset(preset.id)
                                    } label: {
                                        Label("删除预设", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 10-Band Professional Equalizer
            studioCard {
                VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                    HStack {
                        Text("10 段专业均衡器 (EQ)")
                            .font(Theme.Typography.cardTitle)
                        Spacer()
                        Button("保存为预设") {
                            showSavePresetAlert = true
                        }
                        .font(Theme.Typography.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 4) {
                        ForEach(0..<10, id: \.self) { idx in
                            VStack(spacing: 6) {
                                Text(String(format: "%+.0f", studio.eqGains[idx]))
                                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                                    .foregroundStyle(abs(studio.eqGains[idx]) >= 0.5 ? Theme.accent : .secondary)

                                VerticalGainSlider(value: Binding(
                                    get: { studio.eqGains[idx] },
                                    set: { newVal in
                                        if !studio.fxEnabled { studio.fxEnabled = true }
                                        studio.eqGains[idx] = newVal
                                    }
                                ), range: -12...12)
                                .frame(height: 112)

                                Text(AudioEffectPreset.bandLabels[idx])
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    studioSliderRow(
                        title: "前级增益 (Preamp)",
                        valueText: String(format: "%+.1f dB", studio.preampDB),
                        value: Binding(get: { Double(studio.preampDB) }, set: {
                            if !studio.fxEnabled { studio.fxEnabled = true }
                            studio.preampDB = Float($0)
                        }),
                        range: -12...6
                    )
                }
            }

            // Spatial, Environment, Bass, Tube Warmth & Mastering Clarity Fine Controls
            studioCard {
                VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                    Text("空间声场、胆机模拟与母带解析")
                        .font(Theme.Typography.cardTitle)

                    HStack {
                        Text("空间音效")
                            .font(Theme.Typography.body)
                        Spacer()
                        Picker("空间音效", selection: Binding(
                            get: { studio.spatialMode },
                            set: {
                                if $0 != .off && !studio.fxEnabled { studio.fxEnabled = true }
                                studio.spatialMode = $0
                                if $0 != .off && studio.spatialDepth < 0.2 { studio.spatialDepth = 0.6 }
                            }
                        )) {
                            ForEach(AudioSpatialMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .labelsHidden()
                    }

                    if studio.spatialMode != .off {
                        studioSliderRow(
                            title: "空间深度",
                            valueText: "\(Int(studio.spatialDepth * 100))%",
                            value: Binding(get: { Double(studio.spatialDepth) }, set: { studio.spatialDepth = Float($0) }),
                            range: 0...1
                        )
                    }

                    HStack {
                        Text("环境混响")
                            .font(Theme.Typography.body)
                        Spacer()
                        Picker("环境混响", selection: Binding(
                            get: { studio.reverbKind },
                            set: {
                                if $0 != .off && !studio.fxEnabled { studio.fxEnabled = true }
                                studio.reverbKind = $0
                                if $0 != .off && studio.reverbWetMix < 5 { studio.reverbWetMix = 22 }
                            }
                        )) {
                            ForEach(AudioReverbKind.allCases) { kind in
                                Text(kind.rawValue).tag(kind)
                            }
                        }
                        .labelsHidden()
                    }

                    if studio.reverbKind != .off {
                        studioSliderRow(
                            title: "混响湿度",
                            valueText: "\(Int(studio.reverbWetMix))%",
                            value: Binding(get: { Double(studio.reverbWetMix) }, set: { studio.reverbWetMix = Float($0) }),
                            range: 0...75
                        )
                    }

                    studioSliderRow(
                        title: "谐波重低音激励",
                        valueText: "\(Int(studio.bassPunch * 100))%",
                        value: Binding(get: { Double(studio.bassPunch) }, set: {
                            if $0 > 0.01 && !studio.fxEnabled { studio.fxEnabled = true }
                            studio.bassPunch = Float($0)
                        }),
                        range: 0...1
                    )

                    studioSliderRow(
                        title: "高频细节解析",
                        valueText: "\(Int(studio.detailExciter * 100))%",
                        value: Binding(get: { Double(studio.detailExciter) }, set: {
                            if $0 > 0.01 && !studio.fxEnabled { studio.fxEnabled = true }
                            studio.detailExciter = Float($0)
                        }),
                        range: 0...1
                    )

                    studioSliderRow(
                        title: "电子管胆机温暖谐波",
                        valueText: "\(Int(studio.tubeWarmth * 100))%",
                        value: Binding(get: { Double(studio.tubeWarmth) }, set: {
                            if $0 > 0.01 && !studio.fxEnabled { studio.fxEnabled = true }
                            studio.tubeWarmth = Float($0)
                        }),
                        range: 0...1
                    )

                    studioSliderRow(
                        title: "母带瞬态清晰度 & 空气感",
                        valueText: "\(Int(studio.transientClarity * 100))%",
                        value: Binding(get: { Double(studio.transientClarity) }, set: {
                            if $0 > 0.01 && !studio.fxEnabled { studio.fxEnabled = true }
                            studio.transientClarity = Float($0)
                        }),
                        range: 0...1
                    )
                }
            }

            // Device Optimization & Dynamics / Anti-Clipping
            studioCard {
                VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                    Text("设备声学优化与防爆音保护")
                        .font(Theme.Typography.cardTitle)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(DeviceOptimizationProfile.allCases) { profile in
                            let selected = studio.deviceProfile == profile
                            Button {
                                if profile != .none && !studio.fxEnabled { studio.fxEnabled = true }
                                studio.deviceProfile = profile
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: profile.systemImage)
                                        .font(.system(size: 14))
                                        .foregroundStyle(selected ? Theme.accent : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(profile.rawValue)
                                            .font(Theme.Typography.secondary.weight(.medium))
                                            .foregroundStyle(selected ? Theme.accent : .primary)
                                            .lineLimit(1)
                                        Text(profile.subtitle)
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: Theme.Radius.standard)
                                        .fill(selected ? Theme.accent.opacity(0.12) : Color.primary.opacity(0.05))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider().opacity(0.4)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("音量均衡与动态优化")
                                .font(Theme.Typography.body)
                            Text(studio.dynamicsMode.subtitle)
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("动态模式", selection: Binding(
                            get: { studio.dynamicsMode },
                            set: {
                                if $0 != .off && !studio.fxEnabled { studio.fxEnabled = true }
                                studio.dynamicsMode = $0
                            }
                        )) {
                            ForEach(DynamicsMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .labelsHidden()
                    }

                    Toggle(isOn: $studio.antiClippingEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("防爆音母带限幅器 (-1 dBFS)")
                                .font(Theme.Typography.body)
                            Text("大幅增益低音或 EQ 时防止削波失真与爆音")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(Theme.accent)
                }
            }
        }
    }

    // MARK: - Helpers

    private func studioCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(Theme.Spacing.component)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: Theme.Radius.large))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.large)
                    .stroke(cardBorder, lineWidth: 0.75)
            )
    }

    private func studioSliderRow(title: String, valueText: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(Theme.Typography.secondary)
                Spacer()
                Text(valueText)
                    .font(Theme.Typography.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
                .tint(Theme.accent)
        }
    }

}

/// Compact vertical EQ gain fader matching native Apple Music / macOS aesthetics.
private struct VerticalGainSlider: View {
    @Binding var value: Float
    let range: ClosedRange<Float>

    var body: some View {
        GeometryReader { geo in
            let height = max(geo.size.height, 1)
            let normalized = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let knobY = height * (1 - normalized)
            let centerY = height * 0.5

            ZStack {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: 4)
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 4, height: abs(knobY - centerY))
                    .position(x: geo.size.width / 2, y: (knobY + centerY) / 2)
                Circle()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .frame(width: 14, height: 14)
                    .position(x: geo.size.width / 2, y: knobY)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let clampedY = min(max(drag.location.y, 0), height)
                        let ratio = Float(1 - clampedY / height)
                        let raw = range.lowerBound + ratio * (range.upperBound - range.lowerBound)
                        // Snap softly to 0 dB near center.
                        value = abs(raw) < 0.35 ? 0 : (raw * 2).rounded() / 2
                    }
            )
        }
    }
}
