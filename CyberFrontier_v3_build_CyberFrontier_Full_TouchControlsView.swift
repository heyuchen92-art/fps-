import SwiftUI
import UIKit

/// Visual state synced from the UIKit multi-touch surface to SwiftUI overlays.
final class TouchOverlayState: ObservableObject {
    @Published var isJoystickActive: Bool = false
    @Published var joystickOrigin: CGPoint = .zero
    @Published var joystickKnobOffset: CGPoint = .zero
    @Published var isAutoSprinting: Bool = false
    @Published var isFirePressed: Bool = false
    @Published var isJumpPressed: Bool = false
    @Published var isReloadPressed: Bool = false
    @Published var hasUsedLookPad: Bool = false
}

struct TouchControlsView: View {
    @ObservedObject var engine: GameEngine
    @ObservedObject var settings: GameSettings
    let onPauseTapped: () -> Void

    @StateObject private var overlay = TouchOverlayState()

    private let joystickRadius: CGFloat = 58
    private let fireSize: CGFloat = 88
    private let smallBtnSize: CGFloat = 58

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            let fireCenter = CGPoint(x: w - 82, y: h - 98)
            let jumpCenter = CGPoint(x: w - 166, y: h - 68)
            let reloadCenter = CGPoint(x: w - 74, y: h - 196)
            let pauseCenter = CGPoint(x: w - 42, y: 42)
            let idleJoyCenter = CGPoint(x: 118, y: h - 118)

            ZStack {
                // Full-screen genuine multi-touch input capture surface
                MultiTouchSurfaceView(
                    joystickRadius: joystickRadius,
                    fireCenter: fireCenter,
                    fireRadius: fireSize * 0.56,
                    jumpCenter: jumpCenter,
                    jumpRadius: smallBtnSize * 0.62,
                    reloadCenter: reloadCenter,
                    reloadRadius: smallBtnSize * 0.62,
                    pauseCenter: pauseCenter,
                    pauseRadius: 28,
                    overlayState: overlay,
                    onMoveChanged: { vec in
                        engine.setTouchMove(vec)
                    },
                    onLookDelta: { delta in
                        engine.addTouchLookDelta(delta, sensitivity: Float(settings.touchSensitivity))
                    },
                    onFireChanged: { firing in
                        engine.setTouchFiring(firing)
                    },
                    onJump: {
                        engine.triggerTouchJump()
                    },
                    onReload: {
                        engine.triggerTouchReload()
                    },
                    onPause: {
                        SoundManager.shared.playUIClick()
                        onPauseTapped()
                    }
                )
                .ignoresSafeArea()

                // Adaptive Floating Virtual Joystick Visual
                let joyCenter = overlay.isJoystickActive ? overlay.joystickOrigin : idleJoyCenter
                ZStack {
                    // Outer ring
                    Circle()
                        .fill(Color.black.opacity(overlay.isJoystickActive ? 0.30 : 0.16))
                        .frame(width: joystickRadius * 2, height: joystickRadius * 2)
                        .overlay(
                            Circle()
                                .stroke(
                                    overlay.isAutoSprinting
                                        ? Color(hex: "#FFB800")
                                        : Color(hex: "#00F0FF").opacity(overlay.isJoystickActive ? 0.85 : 0.35),
                                    lineWidth: overlay.isAutoSprinting ? 3.0 : 1.8
                                )
                        )

                    // Directional chevrons
                    ForEach(0..<4, id: \.self) { idx in
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Color(hex: "#00F0FF").opacity(overlay.isJoystickActive ? 0.55 : 0.25))
                            .offset(y: -(joystickRadius - 12))
                            .rotationEffect(.degrees(Double(idx) * 90))
                    }

                    // Auto-sprint label when pushed to edge
                    if overlay.isAutoSprinting {
                        Text("SPRINT")
                            .font(.custom("Menlo-Bold", size: 9))
                            .foregroundColor(Color(hex: "#FFB800"))
                            .offset(y: -(joystickRadius + 16))
                    }

                    // Inner thumb knob
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    (overlay.isAutoSprinting ? Color(hex: "#FFB800") : Color(hex: "#00F0FF")).opacity(0.9),
                                    Color(hex: "#0B1628").opacity(0.85)
                                ],
                                center: .center,
                                startRadius: 2,
                                endRadius: 26
                            )
                        )
                        .frame(width: 48, height: 48)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.55), lineWidth: 1.2)
                        )
                        .offset(
                            x: overlay.joystickKnobOffset.x,
                            y: overlay.joystickKnobOffset.y
                        )
                }
                .position(joyCenter)
                .allowsHitTesting(false)

                // Subtle aiming region hint until first swipe
                if !overlay.hasUsedLookPad {
                    HStack(spacing: 6) {
                        Image(systemName: "hand.draw.fill")
                        Text("滑动控制视角")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.45))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.22))
                    .cornerRadius(14)
                    .position(x: w * 0.72, y: h * 0.52)
                    .allowsHitTesting(false)
                }

                // FIRE button (supports hold-to-fire)
                ZStack {
                    Circle()
                        .fill(
                            overlay.isFirePressed
                                ? Color(hex: "#FF2A55").opacity(0.72)
                                : Color(hex: "#FF2A55").opacity(0.28)
                        )
                        .frame(width: fireSize, height: fireSize)
                        .overlay(
                            Circle()
                                .stroke(Color(hex: "#FF5C7C"), lineWidth: overlay.isFirePressed ? 3.5 : 2.0)
                        )
                        .shadow(color: Color(hex: "#FF2A55").opacity(overlay.isFirePressed ? 0.8 : 0.3), radius: 12)

                    VStack(spacing: 2) {
                        Image(systemName: "scope")
                            .font(.system(size: 26, weight: .bold))
                        Text("开火")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(.white)
                }
                .scaleEffect(overlay.isFirePressed ? 0.92 : 1.0)
                .position(fireCenter)
                .allowsHitTesting(false)

                // JUMP button
                ZStack {
                    Circle()
                        .fill(
                            overlay.isJumpPressed
                                ? Color(hex: "#00F0FF").opacity(0.65)
                                : Color.black.opacity(0.32)
                        )
                        .frame(width: smallBtnSize, height: smallBtnSize)
                        .overlay(
                            Circle()
                                .stroke(Color(hex: "#00F0FF").opacity(0.85), lineWidth: 1.8)
                        )
                    VStack(spacing: 1) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                        Text("跳跃")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(.white)
                }
                .scaleEffect(overlay.isJumpPressed ? 0.90 : 1.0)
                .position(jumpCenter)
                .allowsHitTesting(false)

                // RELOAD button
                ZStack {
                    Circle()
                        .fill(
                            engine.isReloading
                                ? Color(hex: "#FFB800").opacity(0.55)
                                : (overlay.isReloadPressed ? Color(hex: "#00E676").opacity(0.6) : Color.black.opacity(0.32))
                        )
                        .frame(width: smallBtnSize, height: smallBtnSize)
                        .overlay(
                            Circle()
                                .stroke(
                                    engine.isReloading ? Color(hex: "#FFB800") : Color(hex: "#00E676").opacity(0.85),
                                    lineWidth: 1.8
                                )
                        )
                    VStack(spacing: 1) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .bold))
                        Text(engine.isReloading ? "装填中" : "换弹")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(.white)
                }
                .scaleEffect(overlay.isReloadPressed ? 0.90 : 1.0)
                .position(reloadCenter)
                .allowsHitTesting(false)

                // PAUSE button (top-right)
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.36))
                        .frame(width: 44, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color(hex: "#00F0FF").opacity(0.75), lineWidth: 1.5)
                        )
                    Image(systemName: "pause.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                .position(pauseCenter)
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }
}

private struct MultiTouchSurfaceView: UIViewRepresentable {
    let joystickRadius: CGFloat
    let fireCenter: CGPoint
    let fireRadius: CGFloat
    let jumpCenter: CGPoint
    let jumpRadius: CGFloat
    let reloadCenter: CGPoint
    let reloadRadius: CGFloat
    let pauseCenter: CGPoint
    let pauseRadius: CGFloat
    let overlayState: TouchOverlayState

    let onMoveChanged: (CGPoint) -> Void
    let onLookDelta: (CGSize) -> Void
    let onFireChanged: (Bool) -> Void
    let onJump: () -> Void
    let onReload: () -> Void
    let onPause: () -> Void

    func makeUIView(context: Context) -> TouchSurfaceUIView {
        let view = TouchSurfaceUIView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        updateConfig(view)
        return view
    }

    func updateUIView(_ uiView: TouchSurfaceUIView, context: Context) {
        updateConfig(uiView)
    }

    private func updateConfig(_ view: TouchSurfaceUIView) {
        view.joystickRadius = joystickRadius
        view.fireCenter = fireCenter
        view.fireRadius = fireRadius
        view.jumpCenter = jumpCenter
        view.jumpRadius = jumpRadius
        view.reloadCenter = reloadCenter
        view.reloadRadius = reloadRadius
        view.pauseCenter = pauseCenter
        view.pauseRadius = pauseRadius
        view.overlayState = overlayState
        view.onMoveChanged = onMoveChanged
        view.onLookDelta = onLookDelta
        view.onFireChanged = onFireChanged
        view.onJump = onJump
        view.onReload = onReload
        view.onPause = onPause
    }
}

private final class TouchSurfaceUIView: UIView {
    var joystickRadius: CGFloat = 58
    var fireCenter: CGPoint = .zero
    var fireRadius: CGFloat = 48
    var jumpCenter: CGPoint = .zero
    var jumpRadius: CGFloat = 34
    var reloadCenter: CGPoint = .zero
    var reloadRadius: CGFloat = 34
    var pauseCenter: CGPoint = .zero
    var pauseRadius: CGFloat = 28
    weak var overlayState: TouchOverlayState?

    var onMoveChanged: ((CGPoint) -> Void)?
    var onLookDelta: ((CGSize) -> Void)?
    var onFireChanged: ((Bool) -> Void)?
    var onJump: (() -> Void)?
    var onReload: (() -> Void)?
    var onPause: (() -> Void)?

    private var joystickTouch: UITouch?
    private var joystickOrigin: CGPoint = .zero
    private var lookTouch: UITouch?
    private var lastLookLocation: CGPoint = .zero
    private var fireTouches = Set<UITouch>()
    private var jumpTouch: UITouch?
    private var reloadTouch: UITouch?

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            resetAllTouches()
        }
    }

    private func resetAllTouches() {
        let hadJoystick = joystickTouch != nil
        let hadFire = !fireTouches.isEmpty
        joystickTouch = nil
        lookTouch = nil
        fireTouches.removeAll()
        jumpTouch = nil
        reloadTouch = nil

        overlayState?.isJoystickActive = false
        overlayState?.joystickKnobOffset = .zero
        overlayState?.isAutoSprinting = false
        overlayState?.isFirePressed = false
        overlayState?.isJumpPressed = false
        overlayState?.isReloadPressed = false

        if hadJoystick { onMoveChanged?(.zero) }
        if hadFire { onFireChanged?(false) }
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let halfWidth = bounds.width * 0.5
        for touch in touches {
            let p = touch.location(in: self)

            // Pause button (top-right)
            if distance(p, pauseCenter) <= pauseRadius {
                onPause?()
                continue
            }

            // Fire button (multi-finger hold safe)
            if distance(p, fireCenter) <= fireRadius {
                fireTouches.insert(touch)
                onFireChanged?(true)
                overlayState?.isFirePressed = true
                continue
            }

            // Jump button
            if distance(p, jumpCenter) <= jumpRadius {
                jumpTouch = touch
                overlayState?.isJumpPressed = true
                onJump?()
                continue
            }

            // Reload button
            if distance(p, reloadCenter) <= reloadRadius {
                reloadTouch = touch
                overlayState?.isReloadPressed = true
                onReload?()
                continue
            }

            // Left half: adaptive floating joystick
            if p.x < halfWidth && joystickTouch == nil {
                joystickTouch = touch
                let clampedX = max(joystickRadius + 16, min(halfWidth - joystickRadius * 0.6, p.x))
                let clampedY = max(joystickRadius + 30, min(bounds.height - joystickRadius - 16, p.y))
                joystickOrigin = CGPoint(x: clampedX, y: clampedY)
                overlayState?.isJoystickActive = true
                overlayState?.joystickOrigin = joystickOrigin
                overlayState?.joystickKnobOffset = .zero
                overlayState?.isAutoSprinting = false
                onMoveChanged?(.zero)
                continue
            }

            // Right half blank area: free 360-degree look drag
            if p.x >= halfWidth && lookTouch == nil {
                lookTouch = touch
                lastLookLocation = p
                if overlayState?.hasUsedLookPad == false {
                    overlayState?.hasUsedLookPad = true
                }
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let p = touch.location(in: self)

            if touch === joystickTouch {
                let dx = p.x - joystickOrigin.x
                let dy = p.y - joystickOrigin.y
                let dist = hypot(dx, dy)
                let clampedDist = min(dist, joystickRadius)
                let angle = atan2(dy, dx)
                let knobOffset = dist > 0.01
                    ? CGPoint(x: cos(angle) * clampedDist, y: sin(angle) * clampedDist)
                    : .zero

                let normX = knobOffset.x / joystickRadius
                let normY = knobOffset.y / joystickRadius
                let magnitude = hypot(normX, normY)
                let sprinting = magnitude > 0.85

                overlayState?.joystickKnobOffset = knobOffset
                overlayState?.isAutoSprinting = sprinting
                // Forward is negative screen Y
                onMoveChanged?(CGPoint(x: normX, y: -normY))
            } else if touch === lookTouch {
                let delta = CGSize(width: p.x - lastLookLocation.x, height: p.y - lastLookLocation.y)
                lastLookLocation = p
                onLookDelta?(delta)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouches(touches)
    }

    private func finishTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            if touch === joystickTouch {
                joystickTouch = nil
                overlayState?.isJoystickActive = false
                overlayState?.joystickKnobOffset = .zero
                overlayState?.isAutoSprinting = false
                onMoveChanged?(.zero)
            }
            if touch === lookTouch {
                lookTouch = nil
            }
            if fireTouches.remove(touch) != nil && fireTouches.isEmpty {
                overlayState?.isFirePressed = false
                onFireChanged?(false)
            }
            if touch === jumpTouch {
                jumpTouch = nil
                overlayState?.isJumpPressed = false
            }
            if touch === reloadTouch {
                reloadTouch = nil
                overlayState?.isReloadPressed = false
            }
        }
    }
}
