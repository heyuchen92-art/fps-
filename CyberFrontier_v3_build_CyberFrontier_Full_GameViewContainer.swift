import SwiftUI
import SceneKit
import UIKit

struct GameViewContainer: UIViewControllerRepresentable {
    let engine: GameEngine
    let graphicsQuality: GraphicsQuality
    let isPointerLocked: Bool
    let isPlaying: Bool
    let onTapToLock: () -> Void

    func makeUIViewController(context: Context) -> GameHostViewController {
        let vc = GameHostViewController()
        vc.configure(engine: engine, quality: graphicsQuality)
        vc.onTapToLock = onTapToLock
        vc.setPointerLocked(isPointerLocked)
        vc.setKeepScreenAwake(isPlaying)
        return vc
    }

    func updateUIViewController(_ uiViewController: GameHostViewController, context: Context) {
        uiViewController.updateQuality(graphicsQuality)
        uiViewController.onTapToLock = onTapToLock
        uiViewController.setPointerLocked(isPointerLocked)
        uiViewController.setKeepScreenAwake(isPlaying)
    }
}

final class GameHostViewController: UIViewController {
    private let scnView = SCNView()
    private var desiredPointerLocked = false
    var onTapToLock: (() -> Void)?

    override var prefersPointerLocked: Bool {
        desiredPointerLocked
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        scnView.translatesAutoresizingMaskIntoConstraints = false
        scnView.backgroundColor = UIColor(hex: "#050A16")
        scnView.allowsCameraControl = false
        scnView.showsStatistics = false
        scnView.isMultipleTouchEnabled = false
        view.addSubview(scnView)

        NSLayoutConstraint.activate([
            scnView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scnView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scnView.topAnchor.constraint(equalTo: view.topAnchor),
            scnView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleViewTap))
        scnView.addGestureRecognizer(tap)
    }

    func configure(engine: GameEngine, quality: GraphicsQuality) {
        scnView.scene = engine.scene
        scnView.pointOfView = engine.cameraNode
        scnView.delegate = engine
        scnView.isPlaying = true
        updateQuality(quality)
    }

    func updateQuality(_ quality: GraphicsQuality) {
        switch quality {
        case .low:
            scnView.antialiasingMode = .none
            scnView.preferredFramesPerSecond = 60
        case .medium:
            scnView.antialiasingMode = .multisampling2X
            scnView.preferredFramesPerSecond = 60
        case .high:
            scnView.antialiasingMode = .multisampling4X
            scnView.preferredFramesPerSecond = 60
        }
    }

    func setPointerLocked(_ locked: Bool) {
        guard desiredPointerLocked != locked else { return }
        desiredPointerLocked = locked
        if #available(iOS 14.0, *) {
            setNeedsUpdateOfPrefersPointerLocked()
        }
    }

    func setKeepScreenAwake(_ awake: Bool) {
        UIApplication.shared.isIdleTimerDisabled = awake
    }

    @objc private func handleViewTap() {
        onTapToLock?()
    }
}
