//
//  OrbView.swift
//  Eureka
//

import RiveRuntime
import SwiftUI
import Combine
import UIKit

enum OrbVisualState: Equatable {
    case idle
    case listening
}

// MARK: - Voice / Rive responsiveness (tune here)

/// Central place to adjust how tightly the orb follows the mic. Higher lerp = less “ease,” more snap each tick.
private enum OrbDynamics {
    /// How often we sample `voiceLevel` and push Rive inputs. Lower = quicker reactions (more CPU wakeups).
    static let tickInterval: TimeInterval = 0.04

    /// While listening: fraction of the error toward mic level closed **per tick** when the mic is **louder** than our smoothed level.
    static let volumeLerpAttack: Double = 0.88
    /// While listening: fraction closed **per tick** when the mic is **quieter** — keep this **higher** than attack so drops don’t “float.”
    static let volumeLerpRelease: Double = 0.96

    /// Exponent on normalized mic (0…1.5); below 1 boosts quieter speech so motion feels more dramatic.
    static let volumeCurveExponent: Double = 0.82
    /// Scales the value sent to Rive `volume` before the 0…100 clamp (higher = bigger swings).
    static let volumeSendGain: Double = 1.12

    /// How fast `idlePulse` chases its target while listening (added to a base). Higher = orb “breathes” with speech faster.
    static let pulseLerpListeningExtra: Double = 0.38
    /// Dampening from boosted mic into pulse height; higher = pulse reacts more to volume shape.
    static let pulseMicWeight: Double = 0.58
    /// Floor added to pulse while listening so very quiet speech still moves a bit.
    static let pulseMicFloor: Double = 14
}

/// Fires on the main run loop so orb smoothing can read the latest `state` / `voiceLevel` from the view.
private final class OrbTickEmitter: ObservableObject {
    @Published private(set) var tick: Int = 0
    private var timer: Timer?

    func start() {
        stop()
        let t = Timer(timeInterval: OrbDynamics.tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick += 1
            }
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    deinit { stop() }
}

struct OrbView: View {
    var state: OrbVisualState = .idle
    var voiceLevel: CGFloat = 0
    /// Square box that stays fixed while the orb scales inside it (default matches standalone previews).
    var layoutSlot: CGFloat = 280
    var idleOrbSize: CGFloat = 180
    /// Visual diameter when listening; Home caps this so orb + transcript fit `HomeView`’s fixed hero height.
    var listeningOrbSize: CGFloat = 250

    /// Bundle file: `Eureka/VoiceOrb2.0.riv` (synchronized app folder). If you export from Rive, replace that copy.
    /// State machine **VoiceOrb** must keep inputs: **isListening** (boolean), **idlePulse** (number), **volume** (number).
    @StateObject private var riveViewModel = RiveViewModel(
        fileName: "VoiceOrb2.0",
        extension: ".riv",
        in: .main,
        stateMachineName: "VoiceOrb",
        fit: .contain,
        alignment: .center,
        autoPlay: true
    )

    @StateObject private var tickEmitter = OrbTickEmitter()

    @State private var phase: Double = 0
    @State private var currentPulse: Double = 50
    @State private var currentVolume: Double = 0
    /// 0 = idle visuals, 1 = listening visuals. Ramps up faster (0.12) than it ramps down (0.055) so idle → listening feels snappy without a snap.
    @State private var listeningBlend: Double = 0
    @State private var riveIsListening: Bool = false
    @State private var volumeFadeTimer: Timer?
    @State private var volumeFadeStartTime: Date?
    @State private var volumeFadeStartValue: Float = 0
    @State private var volumeRampInTimer: Timer?
    @State private var volumeRampInStartTime: Date?
    @State private var lastAppliedRiveVolume: Float = 0
    @State private var idleRetreatTimer: Timer?
    @State private var idleRetreatStartTime: Date?
    @State private var idleRetreatStartPulse: Double = 0
    @State private var isRetreatingToIdleMin: Bool = false
    private let idlePulseMinimum: Double = 0
    private static let orbScaleDuration: TimeInterval = 0.4
    /// Cubic-bezier timing for idle <-> listening scale transitions.
    private let orbScaleAnimation = Animation.timingCurve(0.22, 0.0, 0.2, 1.0, duration: Self.orbScaleDuration)
    @State private var visualSize: CGFloat = 180

    var body: some View {
        riveViewModel
            .view()
            .frame(width: listeningOrbSize, height: listeningOrbSize)
            .scaleEffect(visualSize / max(listeningOrbSize, 1))
            .frame(width: layoutSlot, height: layoutSlot)
            .background(Color.clear)
            .onAppear {
                visualSize = targetOrbSize(for: state)
                listeningBlend = state == .listening ? 1.0 : 0.0
                tickEmitter.start()
                riveIsListening = listeningBlend >= 0.5
                riveViewModel.setInput("isListening", value: riveIsListening)
                applyRiveSmoothedInputs()
                clearRiveHostingSurface()
            }
            .onChange(of: state) { oldState, newState in
                playScaleTransitionHaptic(from: oldState, to: newState)
                withAnimation(orbScaleAnimation) {
                    visualSize = targetOrbSize(for: newState)
                }
            }
            .onChange(of: listeningOrbSize) { _, _ in
                withAnimation(orbScaleAnimation) {
                    visualSize = targetOrbSize(for: state)
                }
            }
            .onChange(of: idleOrbSize) { _, _ in
                withAnimation(orbScaleAnimation) {
                    visualSize = targetOrbSize(for: state)
                }
            }
            .onChange(of: layoutSlot) { _, _ in
                withAnimation(orbScaleAnimation) {
                    visualSize = targetOrbSize(for: state)
                }
            }
            .onDisappear {
                tickEmitter.stop()
                stopVolumeFade()
                stopVolumeRampIn()
                stopIdleRetreat()
            }
            .onChange(of: tickEmitter.tick) { _, _ in
                phase += 0.08

                let targetBlend: Double = isRetreatingToIdleMin ? 0.0 : (state == .listening ? 1.0 : 0.0)
                let blendLerp = targetBlend > listeningBlend ? 0.09 : 0.055
                listeningBlend += (targetBlend - listeningBlend) * blendLerp

                let sineValue = 50 + 50 * sin(phase)
                let mic = Double(voiceLevel)

                let volTarget = state == .listening ? mic : 0.0
                let volLerp: Double = {
                    guard state == .listening else { return 0.04 }
                    return volTarget >= currentVolume ? OrbDynamics.volumeLerpAttack : OrbDynamics.volumeLerpRelease
                }()
                currentVolume += (volTarget - currentVolume) * volLerp

                let cv = max(0, currentVolume)
                let rawBoosted = pow(min(cv, 150) / 100.0, OrbDynamics.volumeCurveExponent) * 145.0
                let pulseListenTarget = rawBoosted * OrbDynamics.pulseMicWeight + OrbDynamics.pulseMicFloor
                let pulseTarget = sineValue * (1 - listeningBlend) + pulseListenTarget * listeningBlend
                let pulseLerp = 0.04 + listeningBlend * OrbDynamics.pulseLerpListeningExtra
                if !isRetreatingToIdleMin {
                    currentPulse += (pulseTarget - currentPulse) * pulseLerp
                }

                let shouldListen = state == .listening

                if shouldListen && !riveIsListening && !isRetreatingToIdleMin {
                    stopVolumeFade()
                    stopVolumeRampIn()
                    startIdleRetreat()
                }

                if !shouldListen && riveIsListening {
                    if volumeFadeTimer == nil {
                        stopIdleRetreat()
                        stopVolumeRampIn()
                        startVolumeFade()
                    }
                }
                applyRiveSmoothedInputs()
                clearRiveHostingSurface()
            }
    }

    private func applyRiveSmoothedInputs() {
        riveViewModel.setInput("idlePulse", value: Float(currentPulse))
        if volumeFadeTimer == nil && volumeRampInTimer == nil {
            let value = riveIsListening ? computedRiveVolume() : Float(0)
            lastAppliedRiveVolume = value
            riveViewModel.setInput("volume", value: value)
        }
    }

    private func computedRiveVolume() -> Float {
        let cv = max(0, currentVolume)
        let boostedVolume = pow(min(cv, 150) / 100.0, OrbDynamics.volumeCurveExponent) * 145.0 * OrbDynamics.volumeSendGain
        let clampedVolume = min(max(boostedVolume, 0), 100)
        return Float(clampedVolume)
    }

    private func startVolumeFade() {
        stopVolumeFade()
        volumeFadeStartTime = Date()
        volumeFadeStartValue = lastAppliedRiveVolume
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
            let elapsed = Date().timeIntervalSince(volumeFadeStartTime ?? Date())
            let progress = min(max(elapsed / 1.0, 0), 1)
            let value = volumeFadeStartValue * Float(1 - progress)
            lastAppliedRiveVolume = value
            riveViewModel.setInput("volume", value: value)
            if progress >= 1 {
                lastAppliedRiveVolume = Float(0)
                riveViewModel.setInput("volume", value: Float(0))
                riveViewModel.setInput("isListening", value: false)
                riveIsListening = false
                stopVolumeFade()
            }
        }
        volumeFadeTimer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopVolumeFade() {
        volumeFadeTimer?.invalidate()
        volumeFadeTimer = nil
        volumeFadeStartTime = nil
    }

    private func startVolumeRampIn() {
        stopVolumeRampIn()
        volumeRampInStartTime = Date()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
            let elapsed = Date().timeIntervalSince(volumeRampInStartTime ?? Date())
            let progress = min(max(elapsed / 0.7, 0), 1)
            let easedProgress = progress * progress * progress
            let value = computedRiveVolume() * Float(easedProgress)
            lastAppliedRiveVolume = value
            riveViewModel.setInput("volume", value: value)
            if progress >= 1 {
                stopVolumeRampIn()
            }
        }
        volumeRampInTimer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopVolumeRampIn() {
        volumeRampInTimer?.invalidate()
        volumeRampInTimer = nil
        volumeRampInStartTime = nil
    }

    private func startIdleRetreat() {
        stopIdleRetreat()
        isRetreatingToIdleMin = true
        idleRetreatStartTime = Date()
        idleRetreatStartPulse = currentPulse
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
            let elapsed = Date().timeIntervalSince(idleRetreatStartTime ?? Date())
            let progress = min(max(elapsed / 1.0, 0), 1)
            let easedProgress = 1 - pow(1 - progress, 3) // ease-out toward idle minimum
            currentPulse = idleRetreatStartPulse + (idlePulseMinimum - idleRetreatStartPulse) * easedProgress
            if progress >= 1 {
                currentPulse = idlePulseMinimum
                stopIdleRetreat()
                listeningBlend = 0
                riveViewModel.setInput("idlePulse", value: Float(idlePulseMinimum))
                riveViewModel.setInput("isListening", value: true)
                riveIsListening = true
                startVolumeRampIn()
            }
        }
        idleRetreatTimer = t
        RunLoop.main.add(t, forMode: .common)
    }

    private func stopIdleRetreat() {
        idleRetreatTimer?.invalidate()
        idleRetreatTimer = nil
        idleRetreatStartTime = nil
        isRetreatingToIdleMin = false
    }

    private func clearRiveHostingSurface() {
        riveViewModel.riveView?.isOpaque = false
        riveViewModel.riveView?.backgroundColor = .clear
    }

    private func targetOrbSize(for visualState: OrbVisualState) -> CGFloat {
        visualState == .listening ? listeningOrbSize : idleOrbSize
    }

    private func playScaleTransitionHaptic(from oldState: OrbVisualState, to newState: OrbVisualState) {
        guard oldState != newState else { return }
        if oldState == .idle, newState == .listening {
            playOrbExpandHaptic()
        } else if oldState == .listening, newState == .idle {
            playOrbShrinkHaptic()
        }
    }

    private func playOrbExpandHaptic() {
        if #available(iOS 17.0, *) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.8)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)
        }
    }

    private func playOrbShrinkHaptic() {
        if #available(iOS 17.0, *) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
        }
    }
}

#Preview("Listening") {
    ZStack {
        EurekaColor.neutral100.ignoresSafeArea()
        OrbView(state: .listening, voiceLevel: 68)
    }
}

#Preview("Idle") {
    ZStack {
        EurekaColor.neutral100.ignoresSafeArea()
        OrbView(state: .idle, voiceLevel: 0)
    }
}
