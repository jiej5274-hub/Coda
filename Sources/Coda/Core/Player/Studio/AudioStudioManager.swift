import Combine
import Foundation
import os

/// Central coordinator for Professional Audio Effects (EQ / Spatial / Reverb /
/// Device Optimization / Dynamics).
///
/// Designed for zero overhead at rest: when effects are disabled, every DSP
/// unit is bypassed.
@MainActor
final class AudioStudioManager: ObservableObject {
    static let shared = AudioStudioManager()

    private struct PersistedState: Codable {
        var fxEnabled: Bool = false
        var selectedPresetID: String = AudioEffectPreset.flat.id
        var eqGains: [Float] = [Float](repeating: 0, count: 10)
        var preampDB: Float = 0
        var reverbKind: AudioReverbKind = .off
        var reverbWetMix: Float = 0
        var spatialMode: AudioSpatialMode = .off
        var spatialDepth: Float = 0
        var stereoWidth: Float = 1.0
        var bassPunch: Float = 0
        var detailExciter: Float = 0
        var tubeWarmth: Float = 0
        var transientClarity: Float = 0
        var dynamicsMode: DynamicsMode = .off
        var deviceProfile: DeviceOptimizationProfile = .none
        var antiClippingEnabled: Bool = true
        var customPresets: [AudioEffectPreset] = []

        init(
            fxEnabled: Bool = false,
            selectedPresetID: String = AudioEffectPreset.flat.id,
            eqGains: [Float] = [Float](repeating: 0, count: 10),
            preampDB: Float = 0,
            reverbKind: AudioReverbKind = .off,
            reverbWetMix: Float = 0,
            spatialMode: AudioSpatialMode = .off,
            spatialDepth: Float = 0,
            stereoWidth: Float = 1.0,
            bassPunch: Float = 0,
            detailExciter: Float = 0,
            tubeWarmth: Float = 0,
            transientClarity: Float = 0,
            dynamicsMode: DynamicsMode = .off,
            deviceProfile: DeviceOptimizationProfile = .none,
            antiClippingEnabled: Bool = true,
            customPresets: [AudioEffectPreset] = []
        ) {
            self.fxEnabled = fxEnabled
            self.selectedPresetID = selectedPresetID
            self.eqGains = eqGains
            self.preampDB = preampDB
            self.reverbKind = reverbKind
            self.reverbWetMix = reverbWetMix
            self.spatialMode = spatialMode
            self.spatialDepth = spatialDepth
            self.stereoWidth = stereoWidth
            self.bassPunch = bassPunch
            self.detailExciter = detailExciter
            self.tubeWarmth = tubeWarmth
            self.transientClarity = transientClarity
            self.dynamicsMode = dynamicsMode
            self.deviceProfile = deviceProfile
            self.antiClippingEnabled = antiClippingEnabled
            self.customPresets = customPresets
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            fxEnabled = try c.decodeIfPresent(Bool.self, forKey: .fxEnabled) ?? false
            selectedPresetID = try c.decodeIfPresent(String.self, forKey: .selectedPresetID) ?? AudioEffectPreset.flat.id
            eqGains = try c.decodeIfPresent([Float].self, forKey: .eqGains) ?? [Float](repeating: 0, count: 10)
            preampDB = try c.decodeIfPresent(Float.self, forKey: .preampDB) ?? 0
            reverbKind = try c.decodeIfPresent(AudioReverbKind.self, forKey: .reverbKind) ?? .off
            reverbWetMix = try c.decodeIfPresent(Float.self, forKey: .reverbWetMix) ?? 0
            spatialMode = try c.decodeIfPresent(AudioSpatialMode.self, forKey: .spatialMode) ?? .off
            spatialDepth = try c.decodeIfPresent(Float.self, forKey: .spatialDepth) ?? 0
            stereoWidth = try c.decodeIfPresent(Float.self, forKey: .stereoWidth) ?? 1.0
            bassPunch = try c.decodeIfPresent(Float.self, forKey: .bassPunch) ?? 0
            detailExciter = try c.decodeIfPresent(Float.self, forKey: .detailExciter) ?? 0
            tubeWarmth = try c.decodeIfPresent(Float.self, forKey: .tubeWarmth) ?? 0
            transientClarity = try c.decodeIfPresent(Float.self, forKey: .transientClarity) ?? 0
            dynamicsMode = try c.decodeIfPresent(DynamicsMode.self, forKey: .dynamicsMode) ?? .off
            deviceProfile = try c.decodeIfPresent(DeviceOptimizationProfile.self, forKey: .deviceProfile) ?? .none
            antiClippingEnabled = try c.decodeIfPresent(Bool.self, forKey: .antiClippingEnabled) ?? true
            customPresets = try c.decodeIfPresent([AudioEffectPreset].self, forKey: .customPresets) ?? []
        }
    }

    private static let log = Logger(subsystem: "wow.caicai.coda", category: "audio-studio")

    // MARK: - Published FX State

    @Published var fxEnabled: Bool = false { didSet { persistAndBroadcast() } }
    @Published var selectedPresetID: String = AudioEffectPreset.flat.id
    @Published var eqGains: [Float] = [Float](repeating: 0, count: 10) { didSet { persistAndBroadcast() } }
    @Published var preampDB: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var reverbKind: AudioReverbKind = .off { didSet { persistAndBroadcast() } }
    @Published var reverbWetMix: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var spatialMode: AudioSpatialMode = .off { didSet { persistAndBroadcast() } }
    @Published var spatialDepth: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var effectStereoWidth: Float = 1.0 { didSet { persistAndBroadcast() } }
    @Published var bassPunch: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var detailExciter: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var tubeWarmth: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var transientClarity: Float = 0 { didSet { persistAndBroadcast() } }
    @Published var dynamicsMode: DynamicsMode = .off { didSet { persistAndBroadcast() } }
    @Published var deviceProfile: DeviceOptimizationProfile = .none { didSet { persistAndBroadcast() } }
    @Published var antiClippingEnabled: Bool = true { didSet { persistAndBroadcast() } }
    @Published private(set) var customPresets: [AudioEffectPreset] = []

    private var isBatchUpdating = false
    private let fileURL: URL

    /// Live render-configuration sink wired by `PlayerService` (macOS & iOS).
    var onRenderConfigurationChanged: ((StudioRenderConfiguration) -> Void)?

    var allPresets: [AudioEffectPreset] {
        AudioEffectPreset.builtInPresets + customPresets
    }

    var isAnyEffectOrTuningActive: Bool {
        currentRenderConfiguration.hasAnyActiveNode
    }

    var currentRenderConfiguration: StudioRenderConfiguration {
        // Pure Vanilla Mode bypasses all Studio FX and pitch/speed DSP for stock dry playback & lowest power.
        if !SettingsManager.shared.enhancedFeaturesEnabled {
            return StudioRenderConfiguration()
        }
        // Low-power mode suspends heavy visualizers and optional EQ/Reverb/Spatial FX.
        if SettingsManager.shared.lowPowerMode {
            return StudioRenderConfiguration(
                fxEnabled: false,
                antiClippingEnabled: false,
                spatialSnapshot: .identity,
                rate: 1.0,
                pitchCents: 0,
                varispeedRate: 1.0
            )
        }
        let useFX = fxEnabled
        // Combine active preset EQ + Device Optimization compensation smoothly.
        var combinedEQ = [Float](repeating: 0, count: 10)
        let devOffsets = deviceProfile.eqOffsets
        var maxPositiveBoost: Float = 0
        for i in 0..<10 {
            let base = useFX && i < eqGains.count ? eqGains[i] : 0
            let dev = useFX ? devOffsets[i] : 0
            let sum = min(max(base + dev, -12), 12)
            combinedEQ[i] = sum
            if sum > maxPositiveBoost { maxPositiveBoost = sum }
        }
        // Automatic headroom guard when EQ boosts stack with device optimization.
        let autoHeadroom: Float = maxPositiveBoost > 4.0 ? -(maxPositiveBoost - 4.0) * 0.45 : 0
        let totalPreamp = useFX ? min(max(preampDB + autoHeadroom, -12), 6) : 0

        let combinedWidth: Float = {
            let fxW = useFX ? (effectStereoWidth + deviceProfile.stereoWidthBoost) : 1.0
            return min(max(fxW, 0.0), 2.0)
        }()

        let combinedBass = useFX ? min(max(bassPunch + deviceProfile.bassPunchBoost, 0), 1) : 0
        let combinedExciter = useFX ? min(max(detailExciter, 0), 1) : 0
        let combinedTube = useFX ? min(max(tubeWarmth + deviceProfile.tubeWarmthBoost, 0), 1) : 0
        let combinedClarity = useFX ? min(max(transientClarity + deviceProfile.transientClarityBoost, 0), 1) : 0
        let crossfeed = useFX ? deviceProfile.headphoneCrossfeed : 0

        // Only engage the dynamics compressor when explicitly enabled by the user's FX preset/mode.
        // Never secretly insert a -20 dB compressor on iOS just because AutoMix is enabled.
        let effectiveDynamics: DynamicsMode = (useFX && dynamicsMode != .off) ? dynamicsMode : .off
        let spatial = StudioDSPSnapshot(
            stereoWidth: combinedWidth,
            balance: 0,
            spatialMode: useFX ? spatialMode : .off,
            spatialDepth: useFX ? spatialDepth : 0,
            headphoneCrossfeed: crossfeed,
            bassPunch: combinedBass,
            detailExciter: combinedExciter,
            tubeWarmth: combinedTube,
            transientClarity: combinedClarity,
            formantShift: 0,
            dspVocalSuppression: 0,
            softLimiterEnabled: antiClippingEnabled && (useFX || effectiveDynamics != .off)
        )

        return StudioRenderConfiguration(
            fxEnabled: useFX || effectiveDynamics != .off,
            eqGains: combinedEQ,
            preampDB: totalPreamp,
            reverbKind: useFX ? reverbKind : .off,
            reverbWetMix: useFX ? reverbWetMix : 0,
            dynamicsMode: effectiveDynamics,
            antiClippingEnabled: antiClippingEnabled,
            spatialSnapshot: spatial,
            rate: 1.0,
            pitchCents: 0,
            varispeedRate: 1.0
        )
    }

    init(fileURL: URL = CodaDirectories.applicationSupport("Studio").appendingPathComponent("audio-studio.json")) {
        self.fileURL = fileURL
        loadPersistedState()
    }

    // MARK: - Preset Selection & Custom Presets

    func selectPreset(_ preset: AudioEffectPreset) {
        isBatchUpdating = true
        selectedPresetID = preset.id
        fxEnabled = preset.id != AudioEffectPreset.flat.id
        eqGains = preset.eqGains
        preampDB = preset.preampDB
        reverbKind = preset.reverbKind
        reverbWetMix = preset.reverbWetMix
        spatialMode = preset.spatialMode
        spatialDepth = preset.spatialDepth
        effectStereoWidth = preset.stereoWidth
        bassPunch = preset.bassPunch
        detailExciter = preset.detailExciter
        tubeWarmth = preset.tubeWarmth
        transientClarity = preset.transientClarity
        dynamicsMode = preset.dynamicsMode
        isBatchUpdating = false
        persistAndBroadcast()
    }

    func resetEffectsToFlat() {
        isBatchUpdating = true
        fxEnabled = false
        selectedPresetID = AudioEffectPreset.flat.id
        eqGains = [Float](repeating: 0, count: 10)
        preampDB = 0
        reverbKind = .off
        reverbWetMix = 0
        spatialMode = .off
        spatialDepth = 0
        effectStereoWidth = 1.0
        bassPunch = 0
        detailExciter = 0
        tubeWarmth = 0
        transientClarity = 0
        dynamicsMode = .off
        deviceProfile = .none
        isBatchUpdating = false
        persistAndBroadcast()
    }

    @discardableResult
    func saveCurrentAsCustomPreset(name: String) -> AudioEffectPreset {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "自定义音效 \(customPresets.count + 1)" : String(trimmed.prefix(32))
        let preset = AudioEffectPreset(
            id: "custom.\(UUID().uuidString)",
            name: title,
            category: .custom,
            summary: "自定义 10 段均衡与空间参数",
            eqGains: eqGains,
            preampDB: preampDB,
            reverbKind: reverbKind,
            reverbWetMix: reverbWetMix,
            spatialMode: spatialMode,
            spatialDepth: spatialDepth,
            stereoWidth: effectStereoWidth,
            bassPunch: bassPunch,
            detailExciter: detailExciter,
            tubeWarmth: tubeWarmth,
            transientClarity: transientClarity,
            dynamicsMode: dynamicsMode,
            isBuiltIn: false
        )
        customPresets.append(preset)
        selectedPresetID = preset.id
        persistState()
        return preset
    }

    func deleteCustomPreset(_ id: String) {
        customPresets.removeAll { $0.id == id }
        if selectedPresetID == id {
            selectedPresetID = AudioEffectPreset.flat.id
        }
        persistState()
    }

    func broadcast() {
        onRenderConfigurationChanged?(currentRenderConfiguration)
    }

    private func persistAndBroadcast() {
        guard !isBatchUpdating else { return }
        broadcast()
        persistState()
    }

    private func loadPersistedState() {
        guard let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode(PersistedState.self, from: data) else { return }
        isBatchUpdating = true
        fxEnabled = saved.fxEnabled
        selectedPresetID = saved.selectedPresetID
        eqGains = saved.eqGains.count == 10 ? saved.eqGains : [Float](repeating: 0, count: 10)
        preampDB = saved.preampDB
        reverbKind = saved.reverbKind
        reverbWetMix = saved.reverbWetMix
        spatialMode = saved.spatialMode
        spatialDepth = saved.spatialDepth
        effectStereoWidth = saved.stereoWidth
        bassPunch = saved.bassPunch
        detailExciter = saved.detailExciter
        tubeWarmth = saved.tubeWarmth
        transientClarity = saved.transientClarity
        dynamicsMode = saved.dynamicsMode
        deviceProfile = saved.deviceProfile
        antiClippingEnabled = saved.antiClippingEnabled
        customPresets = saved.customPresets
        isBatchUpdating = false
    }

    private func persistState() {
        let state = PersistedState(
            fxEnabled: fxEnabled,
            selectedPresetID: selectedPresetID,
            eqGains: eqGains,
            preampDB: preampDB,
            reverbKind: reverbKind,
            reverbWetMix: reverbWetMix,
            spatialMode: spatialMode,
            spatialDepth: spatialDepth,
            stereoWidth: effectStereoWidth,
            bassPunch: bassPunch,
            detailExciter: detailExciter,
            tubeWarmth: tubeWarmth,
            transientClarity: transientClarity,
            dynamicsMode: dynamicsMode,
            deviceProfile: deviceProfile,
            antiClippingEnabled: antiClippingEnabled,
            customPresets: customPresets
        )
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            Self.log.error("Failed to save audio studio state: \(error.localizedDescription, privacy: .public)")
        }
    }
}
