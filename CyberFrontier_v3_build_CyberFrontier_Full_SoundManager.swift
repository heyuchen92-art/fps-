import Foundation
import AVFoundation

final class SoundManager {
    static let shared = SoundManager()

    private let engine = AVAudioEngine()
    private let sampleRate: Double = 44_100
    private var audioFormat: AVAudioFormat?
    private var sfxNodes: [AVAudioPlayerNode] = []
    private var nodeIndex = 0
    private let audioQueue = DispatchQueue(label: "com.cyberfrontier.audio", qos: .userInteractive)

    private var laserShotBuffer: AVAudioPCMBuffer?
    private var enemyShotBuffer: AVAudioPCMBuffer?
    private var reloadBuffer: AVAudioPCMBuffer?
    private var hitBuffer: AVAudioPCMBuffer?
    private var headshotBuffer: AVAudioPCMBuffer?
    private var killBuffer: AVAudioPCMBuffer?
    private var jumpBuffer: AVAudioPCMBuffer?
    private var hurtBuffer: AVAudioPCMBuffer?
    private var uiClickBuffer: AVAudioPCMBuffer?
    private var purchaseBuffer: AVAudioPCMBuffer?

    var isEnabled: Bool = true
    var masterVolume: Float = 0.85

    private var isStarted = false

    private init() {
        setupEngine()
        buildBuffers()
    }

    private func setupEngine() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Audio session may fail in simulator/restricted preview; keep silent safely
        }

        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            return
        }
        audioFormat = fmt

        for _ in 0..<10 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: fmt)
            sfxNodes.append(node)
        }

        engine.prepare()
        startEngineIfNeeded()
    }

    private func startEngineIfNeeded() {
        guard !isStarted else { return }
        do {
            try engine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }

    private func makeBuffer(duration: Double, generator: (Double, Double) -> Float) -> AVAudioPCMBuffer? {
        guard let fmt = audioFormat else { return nil }
        let frameCount = AVAudioFrameCount(max(1, Int(sampleRate * duration)))
        guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frameCount) else { return nil }
        buf.frameLength = frameCount
        guard let channelData = buf.floatChannelData?[0] else { return nil }
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let progress = Double(i) / Double(frameCount)
            channelData[i] = max(-1.0, min(1.0, generator(t, progress)))
        }
        return buf
    }

    private func buildBuffers() {
        laserShotBuffer = makeBuffer(duration: 0.13) { t, p in
            let freq = 620.0 * pow(0.14, p)
            let tone = sin(2.0 * .pi * freq * t)
            let noise = Float.random(in: -1.0...1.0)
            let env = Float(pow(1.0 - p, 2.3))
            return (Float(tone) * 0.62 + noise * 0.34) * env * 0.55
        }

        enemyShotBuffer = makeBuffer(duration: 0.14) { t, p in
            let freq = 420.0 * pow(0.22, p)
            let saw = (t * freq).truncatingRemainder(dividingBy: 1.0) * 2.0 - 1.0
            let env = Float(pow(1.0 - p, 1.9))
            let noise = Float.random(in: -1.0...1.0)
            return (Float(saw) * 0.45 + noise * 0.25) * env * 0.45
        }

        reloadBuffer = makeBuffer(duration: 0.28) { t, p in
            let click1 = (t < 0.05) ? sin(2.0 * .pi * 920.0 * t) * exp(-t * 60.0) : 0.0
            let click2 = (t > 0.16 && t < 0.24) ? sin(2.0 * .pi * 1350.0 * (t - 0.16)) * exp(-(t - 0.16) * 55.0) : 0.0
            return Float(click1 + click2) * 0.5
        }

        hitBuffer = makeBuffer(duration: 0.055) { t, p in
            let env = Float(1.0 - p)
            return Float(sin(2.0 * .pi * 1650.0 * t)) * env * 0.4
        }

        headshotBuffer = makeBuffer(duration: 0.16) { t, p in
            let f1 = sin(2.0 * .pi * 1480.0 * t)
            let f2 = sin(2.0 * .pi * 2220.0 * t)
            let env = Float(pow(1.0 - p, 1.8))
            return Float(f1 * 0.45 + f2 * 0.55) * env * 0.48
        }

        killBuffer = makeBuffer(duration: 0.22) { t, p in
            let freq = p < 0.45 ? 880.0 : 1320.0
            let env = Float(pow(1.0 - p, 1.5))
            return Float(sin(2.0 * .pi * freq * t)) * env * 0.45
        }

        jumpBuffer = makeBuffer(duration: 0.14) { t, p in
            let freq = 140.0 + 380.0 * p
            let env = Float(sin(p * .pi))
            return Float(sin(2.0 * .pi * freq * t)) * env * 0.28
        }

        hurtBuffer = makeBuffer(duration: 0.18) { t, p in
            let freq = 135.0 * pow(0.45, p)
            let noise = Float.random(in: -1.0...1.0) * 0.3
            let env = Float(pow(1.0 - p, 1.6))
            return (Float(sin(2.0 * .pi * freq * t)) * 0.7 + noise) * env * 0.65
        }

        uiClickBuffer = makeBuffer(duration: 0.04) { t, p in
            Float(sin(2.0 * .pi * 1120.0 * t)) * Float(1.0 - p) * 0.25
        }

        purchaseBuffer = makeBuffer(duration: 0.26) { t, p in
            let freq = p < 0.5 ? 784.0 : 1175.0
            let env = Float(pow(1.0 - p, 1.3))
            return Float(sin(2.0 * .pi * freq * t)) * env * 0.35
        }
    }

    private func play(_ buffer: AVAudioPCMBuffer?, volume: Float = 1.0, pan: Float = 0.0) {
        guard isEnabled, masterVolume > 0.01, let buffer = buffer, !sfxNodes.isEmpty else { return }
        audioQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.isStarted || !self.engine.isRunning {
                self.isStarted = false
                self.startEngineIfNeeded()
                guard self.isStarted else { return }
            }
            let node = self.sfxNodes[self.nodeIndex % self.sfxNodes.count]
            self.nodeIndex &+= 1
            node.stop()
            node.volume = max(0.0, min(1.0, volume * self.masterVolume))
            node.pan = max(-1.0, min(1.0, pan))
            node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            if !node.isPlaying {
                node.play()
            }
        }
    }

    func playShot() { play(laserShotBuffer, volume: 0.9) }
    func playReload() { play(reloadBuffer, volume: 0.85) }
    func playHit() { play(hitBuffer, volume: 0.7) }
    func playHeadshot() { play(headshotBuffer, volume: 0.95) }
    func playKill() { play(killBuffer, volume: 0.9) }
    func playJump() { play(jumpBuffer, volume: 0.65) }
    func playHurt() { play(hurtBuffer, volume: 0.95) }
    func playUIClick() { play(uiClickBuffer, volume: 0.6) }
    func playPurchase() { play(purchaseBuffer, volume: 0.85) }

    /// Distance-attenuated stereo-panned 3D gunshot sound for remote players and AI enemies.
    func playSpatialShot(distance: Float, pan: Float, isEnemy: Bool) {
        let clampedDist = max(1.0, distance)
        let maxHearingDist: Float = 68.0
        guard clampedDist < maxHearingDist else { return }
        let atten = max(0.04, pow(1.0 - (clampedDist / maxHearingDist), 1.8))
        play(isEnemy ? enemyShotBuffer : laserShotBuffer, volume: atten * 0.85, pan: pan)
    }
}
