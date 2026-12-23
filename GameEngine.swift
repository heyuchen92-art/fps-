import Foundation
import SceneKit
import GameController
import UIKit
import Combine

enum GamePhase: Equatable {
    case menu
    case playing
    case paused
    case gameOver
}

final class GameEngine: NSObject, ObservableObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let playerNode = SCNNode()
    let cameraNode = SCNNode()
    private let weaponRootNode = SCNNode()
    private let muzzleFlashNode = SCNNode()
    private let muzzlePointNode = SCNNode()
    private let magazineNode = SCNNode()
    private let proOpticHoodNode = SCNNode()
    private let rightRailNode = SCNNode()
    private let compensatorNode = SCNNode()
    private let effectsNode = SCNNode()
    private let enemiesRootNode = SCNNode()
    private let remotePlayersRootNode = SCNNode()

    private let weaponBodyMat = SCNMaterial()
    private let weaponSecondaryMat = SCNMaterial()
    private let weaponAccentMat = SCNMaterial()
    private let weaponLensMat = SCNMaterial()
    private let mechGauntletMat = SCNMaterial()
    private let mechCoreMat = SCNMaterial()

    @Published var phase: GamePhase = .menu
    @Published var health: Float = 100
    @Published var maxHealth: Float = 100
    @Published var ammo: Int = 30
    @Published var maxAmmo: Int = 30
    @Published var reserveAmmo: Int = 180
    @Published var isReloading: Bool = false
    @Published var reloadProgress: Double = 0
    @Published var score: Int = 0
    @Published var wave: Int = 1
    @Published var killsThisMatch: Int = 0
    @Published var headshotsThisMatch: Int = 0
    @Published var coinsEarnedThisMatch: Int = 0
    @Published var isMultiplayerMatch: Bool = false
    @Published var isCoopMode: Bool = false
    @Published var isDeadInMultiplayer: Bool = false
    @Published var respawnCountdown: Int = 0
    @Published var hitmarkerStrength: Double = 0
    @Published var hitmarkerIsHeadshot: Bool = false
    @Published var hurtFlashStrength: Double = 0
    @Published var isSprintingUI: Bool = false
    @Published var isADS: Bool = false
    @Published var toastMessage: String? = nil
    @Published var toastColorHex: String = "#00F0FF"
    @Published var hasExternalMouse: Bool = false

    private let settings: GameSettings
    private let network = NetworkManager.shared

    private var obstacles: [ObstacleData] = []
    private var enemies: [String: EnemyEntity] = [:]
    private var remotePlayers: [String: RemotePlayerEntity] = [:]
    private var tracers: [BulletTracer] = []
    private var bursts: [ParticleBurst] = []
    private var rewardedEnemyIDs: Set<String> = []

    private let eyeHeight: Float = 2.65
    private let playerRadius: Float = 0.65
    private let arenaHalfExtent: Float = 52.0
    private let spawnPoints: [SCNVector3] = [
        SCNVector3(-36, 0, -36),
        SCNVector3(36, 0, 36),
        SCNVector3(-36, 0, 36),
        SCNVector3(36, 0, -36)
    ]

    private var yaw: Float = 0
    private var pitch: Float = 0
    private var verticalVelocity: Float = 0
    private var isGrounded: Bool = true
    private var lastFrameTime: TimeInterval = 0
    private var fireCooldown: TimeInterval = 0
    private var reloadTimer: TimeInterval = 0
    private var recoilPitch: Float = 0
    private var bobTimer: Float = 0
    private var timeSinceLastHurt: TimeInterval = 0
    private var muzzleFlashTimer: TimeInterval = 0
    private var respawnTimer: TimeInterval = 0
    private var wavePendingTimer: TimeInterval = 0
    private var toastClearTimer: TimeInterval = 0

    // Sync timers
    private var stateBroadcastAccumulator: TimeInterval = 0
    private var aiSnapshotAccumulator: TimeInterval = 0

    // Thread-safe input storage
    private let inputLock = NSLock()
    private var touchMoveVector: CGPoint = .zero
    private var touchLookAccumulator: CGSize = .zero
    private var touchFiring: Bool = false
    private var touchJumpQueued: Bool = false
    private var touchReloadQueued: Bool = false

    private var mouseLookAccumulator: CGSize = .zero
    private var mouseFiring: Bool = false
    private var mouseADS: Bool = false

    private var pressedKeys = Set<GCKeyCode>()
    private var connectedKeyboard: GCKeyboard?
    private var connectedMouse: GCMouse?

    // Thread-safe incoming network event buffer
    private let networkQueueLock = NSLock()
    private var pendingNetworkEvents: [(String, [String: Any])] = []

    private var observers: [NSObjectProtocol] = []

    init(settings: GameSettings) {
        self.settings = settings
        super.init()

        SoundManager.shared.isEnabled = settings.soundEnabled
        SoundManager.shared.masterVolume = Float(settings.soundVolume)

        setupScene()
        buildArena()
        buildWeaponViewModel()
        refreshWeaponAndMechAppearance()
        setupGameControllerObservers()

        network.onGameEvent = { [weak self] event, payload in
            guard let self = self else { return }
            self.networkQueueLock.lock()
            self.pendingNetworkEvents.append((event, payload))
            self.networkQueueLock.unlock()
        }
    }

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Scene Construction

    private func setupScene() {
        scene.background.contents = UIColor(hex: "#050A16")
        scene.fogColor = UIColor(hex: "#081226")
        scene.fogStartDistance = 26
        scene.fogEndDistance = 120
        scene.fogDensityExponent = 1.4

        // Camera & Player Rig
        playerNode.position = SCNVector3(0, eyeHeight, 18)
        scene.rootNode.addChildNode(playerNode)

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = CGFloat(settings.fieldOfView)
        cameraNode.camera?.zNear = 0.08
        cameraNode.camera?.zFar = 220
        playerNode.addChildNode(cameraNode)

        // Ambient & Directional Cyberpunk Lighting
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor(hex: "#5078A8")
        ambient.light?.intensity = 620
        scene.rootNode.addChildNode(ambient)

        let dir = SCNNode()
        dir.light = SCNLight()
        dir.light?.type = .directional
        dir.light?.color = UIColor(hex: "#D6ECFF")
        dir.light?.intensity = 980
        dir.eulerAngles = SCNVector3(-Float.pi / 3.0, Float.pi / 5.0, 0)
        scene.rootNode.addChildNode(dir)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.color = UIColor(hex: "#00F0FF")
        rim.light?.intensity = 650
        rim.light?.attenuationEndDistance = 45
        rim.position = SCNVector3(0, 12, 0)
        scene.rootNode.addChildNode(rim)

        scene.rootNode.addChildNode(effectsNode)
        scene.rootNode.addChildNode(enemiesRootNode)
        scene.rootNode.addChildNode(remotePlayersRootNode)
    }

    private func makeNeonGridTexture() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(hex: "#0B1324").cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            // Subtle minor grid
            cg.setStrokeColor(UIColor(hex: "#122645").cgColor)
            cg.setLineWidth(2)
            for step in stride(from: 0, through: 512, by: 64) {
                cg.move(to: CGPoint(x: step, y: 0))
                cg.addLine(to: CGPoint(x: step, y: 512))
                cg.move(to: CGPoint(x: 0, y: step))
                cg.addLine(to: CGPoint(x: 512, y: step))
            }
            cg.strokePath()

            // Glowing major tile border
            cg.setStrokeColor(UIColor(hex: "#00F0FF", alpha: 0.36).cgColor)
            cg.setLineWidth(4)
            cg.stroke(CGRect(x: 2, y: 2, width: 508, height: 508))
        }
    }

    private func buildArena() {
        // Textured grid floor
        let floorGeo = SCNFloor()
        floorGeo.reflectivity = 0.06
        let floorMat = SCNMaterial()
        floorMat.diffuse.contents = makeNeonGridTexture()
        floorMat.diffuse.wrapS = .repeat
        floorMat.diffuse.wrapT = .repeat
        floorMat.diffuse.contentsTransform = SCNMatrix4MakeScale(30, 30, 1)
        floorMat.roughness.contents = 0.72
        floorGeo.materials = [floorMat]
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.name = "ARENA_FLOOR"
        scene.rootNode.addChildNode(floorNode)

        // Materials
        let coverMat = SCNMaterial()
        coverMat.diffuse.contents = UIColor(hex: "#16243D")
        coverMat.metalness.contents = 0.55
        coverMat.roughness.contents = 0.42

        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = UIColor(hex: "#0E1A30")
        wallMat.metalness.contents = 0.65

        let cyanStripMat = SCNMaterial()
        cyanStripMat.diffuse.contents = UIColor(hex: "#00F0FF")
        cyanStripMat.emission.contents = UIColor(hex: "#00F0FF")
        cyanStripMat.lightingModel = .constant

        let magentaStripMat = SCNMaterial()
        magentaStripMat.diffuse.contents = UIColor(hex: "#FF2A85")
        magentaStripMat.emission.contents = UIColor(hex: "#FF2A85")
        magentaStripMat.lightingModel = .constant

        func addBoxObstacle(x: Float, y: Float, z: Float, w: Float, h: Float, d: Float, neon: SCNMaterial?, useWallMat: Bool = false) {
            let geo = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: 0.08)
            geo.materials = [useWallMat ? wallMat : coverMat]
            let node = SCNNode(geometry: geo)
            node.position = SCNVector3(x, y, z)
            node.name = "ARENA_COVER"
            scene.rootNode.addChildNode(node)

            if let strip = neon {
                let sGeo = SCNBox(width: CGFloat(w + 0.06), height: 0.14, length: CGFloat(d + 0.06), chamferRadius: 0.02)
                sGeo.materials = [strip]
                let sNode = SCNNode(geometry: sGeo)
                sNode.position = SCNVector3(x, y + h * 0.5 - 0.16, z)
                scene.rootNode.addChildNode(sNode)
            }

            obstacles.append(ObstacleData(center: SCNVector3(x, y, z), halfExtents: SCNVector3(w * 0.5, h * 0.5, d * 0.5)))
        }

        // Arena Perimeter Walls
        let span = arenaHalfExtent * 2 + 2
        addBoxObstacle(x: 0, y: 4, z: -arenaHalfExtent, w: span, h: 8, d: 2, neon: cyanStripMat, useWallMat: true)
        addBoxObstacle(x: 0, y: 4, z: arenaHalfExtent, w: span, h: 8, d: 2, neon: cyanStripMat, useWallMat: true)
        addBoxObstacle(x: -arenaHalfExtent, y: 4, z: 0, w: 2, h: 8, d: span, neon: magentaStripMat, useWallMat: true)
        addBoxObstacle(x: arenaHalfExtent, y: 4, z: 0, w: 2, h: 8, d: span, neon: magentaStripMat, useWallMat: true)

        // Central Reactor Pillar
        addBoxObstacle(x: 0, y: 3.0, z: 0, w: 5.5, h: 6.0, d: 5.5, neon: cyanStripMat)

        // Inner Symmetrical Tactical Cover
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                addBoxObstacle(x: sx * 14, y: 1.5, z: sz * 14, w: 6.5, h: 3.0, d: 1.8, neon: cyanStripMat)
                addBoxObstacle(x: sx * 24, y: 3.5, z: sz * 8, w: 3.2, h: 7.0, d: 3.2, neon: magentaStripMat)
                addBoxObstacle(x: sx * 8, y: 1.2, z: sz * 26, w: 5.0, h: 2.4, d: 2.2, neon: cyanStripMat)
                addBoxObstacle(x: sx * 30, y: 2.0, z: sz * 28, w: 4.4, h: 4.0, d: 4.4, neon: magentaStripMat)
            }
        }
    }

    private func buildWeaponViewModel() {
        weaponRootNode.position = SCNVector3(0.30, -0.25, -0.52)
        cameraNode.addChildNode(weaponRootNode)

        // Receiver body
        let bodyGeo = SCNBox(width: 0.11, height: 0.14, length: 0.62, chamferRadius: 0.015)
        bodyGeo.materials = [weaponBodyMat]
        let body = SCNNode(geometry: bodyGeo)
        weaponRootNode.addChildNode(body)

        // Lower grip/handguard
        let lowerGeo = SCNBox(width: 0.09, height: 0.08, length: 0.42, chamferRadius: 0.01)
        lowerGeo.materials = [weaponSecondaryMat]
        let lower = SCNNode(geometry: lowerGeo)
        lower.position = SCNVector3(0, -0.07, -0.06)
        weaponRootNode.addChildNode(lower)

        // Barrel
        let barrelGeo = SCNCylinder(radius: 0.022, height: 0.36)
        barrelGeo.materials = [weaponSecondaryMat]
        let barrel = SCNNode(geometry: barrelGeo)
        barrel.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        barrel.position = SCNVector3(0, 0.02, -0.44)
        weaponRootNode.addChildNode(barrel)

        // Glowing top energy rail
        let railGeo = SCNBox(width: 0.04, height: 0.022, length: 0.56, chamferRadius: 0.004)
        railGeo.materials = [weaponAccentMat]
        let rail = SCNNode(geometry: railGeo)
        rail.position = SCNVector3(0, 0.08, -0.04)
        weaponRootNode.addChildNode(rail)

        // Glowing side strips
        let sideGeo = SCNBox(width: 0.116, height: 0.018, length: 0.44, chamferRadius: 0.003)
        sideGeo.materials = [weaponAccentMat]
        let side = SCNNode(geometry: sideGeo)
        side.position = SCNVector3(0, 0.01, -0.08)
        weaponRootNode.addChildNode(side)

        // Magazine node (scales slightly when extended mag equipped)
        let magGeo = SCNBox(width: 0.065, height: 0.22, length: 0.11, chamferRadius: 0.01)
        magGeo.materials = [weaponSecondaryMat]
        magazineNode.geometry = magGeo
        magazineNode.position = SCNVector3(0, -0.17, -0.08)
        magazineNode.eulerAngles = SCNVector3(0.22, 0, 0)
        weaponRootNode.addChildNode(magazineNode)

        // Attachment: Holo Sight (proOpticHoodNode)
        let hoodGeo = SCNBox(width: 0.08, height: 0.065, length: 0.11, chamferRadius: 0.008)
        hoodGeo.materials = [weaponSecondaryMat]
        proOpticHoodNode.geometry = hoodGeo
        proOpticHoodNode.position = SCNVector3(0, 0.125, 0.05)

        let lensGeo = SCNBox(width: 0.06, height: 0.044, length: 0.01, chamferRadius: 0.002)
        lensGeo.materials = [weaponLensMat]
        let lens = SCNNode(geometry: lensGeo)
        lens.position = SCNVector3(0, 0, -0.03)
        proOpticHoodNode.addChildNode(lens)
        weaponRootNode.addChildNode(proOpticHoodNode)

        // Attachment: Rapid Rail (rightRailNode)
        let rrGeo = SCNBox(width: 0.035, height: 0.045, length: 0.34, chamferRadius: 0.005)
        rrGeo.materials = [weaponAccentMat]
        rightRailNode.geometry = rrGeo
        rightRailNode.position = SCNVector3(0.075, 0.01, -0.18)
        weaponRootNode.addChildNode(rightRailNode)

        // Attachment: Compensator (compensatorNode)
        let compGeo = SCNBox(width: 0.06, height: 0.06, length: 0.12, chamferRadius: 0.01)
        compGeo.materials = [weaponAccentMat]
        compensatorNode.geometry = compGeo
        compensatorNode.position = SCNVector3(0, 0.02, -0.62)
        weaponRootNode.addChildNode(compensatorNode)

        // Mech Gauntlet Forearm reflecting player's mech skin
        let armGeo = SCNBox(width: 0.12, height: 0.11, length: 0.34, chamferRadius: 0.02)
        armGeo.materials = [mechGauntletMat]
        let arm = SCNNode(geometry: armGeo)
        arm.position = SCNVector3(0.06, -0.16, 0.24)
        arm.eulerAngles = SCNVector3(0.18, -0.12, 0)
        weaponRootNode.addChildNode(arm)

        let wristCoreGeo = SCNBox(width: 0.126, height: 0.025, length: 0.10, chamferRadius: 0.006)
        wristCoreGeo.materials = [mechCoreMat]
        let wristCore = SCNNode(geometry: wristCoreGeo)
        wristCore.position = SCNVector3(0.06, -0.11, 0.16)
        weaponRootNode.addChildNode(wristCore)

        // Muzzle reference & flash
        muzzlePointNode.position = SCNVector3(0, 0.02, -0.68)
        weaponRootNode.addChildNode(muzzlePointNode)

        let flashMat = SCNMaterial()
        flashMat.diffuse.contents = UIColor(hex: "#FFE066")
        flashMat.emission.contents = UIColor(hex: "#FFB800")
        flashMat.lightingModel = .constant
        let flashGeo = SCNBox(width: 0.16, height: 0.16, length: 0.16, chamferRadius: 0.03)
        flashGeo.materials = [flashMat]
        muzzleFlashNode.geometry = flashGeo
        muzzleFlashNode.position = SCNVector3(0, 0.02, -0.72)
        muzzleFlashNode.eulerAngles = SCNVector3(0.5, 0.7, 0.4)
        muzzleFlashNode.isHidden = true
        weaponRootNode.addChildNode(muzzleFlashNode)
    }

    func currentAttachmentSnapshot() -> AttachmentSnapshot {
        settings.attachmentSnapshot
    }

    func refreshWeaponAndMechAppearance() {
        let ws = settings.currentWeaponSkin
        let ms = settings.currentMechSkin
        let att = currentAttachmentSnapshot()

        weaponBodyMat.diffuse.contents = ws.bodyColor
        weaponBodyMat.metalness.contents = 0.72
        weaponBodyMat.roughness.contents = 0.28

        weaponSecondaryMat.diffuse.contents = ws.secondaryColor
        weaponSecondaryMat.metalness.contents = 0.65
        weaponSecondaryMat.roughness.contents = 0.35

        weaponAccentMat.diffuse.contents = ws.accentColor
        weaponAccentMat.emission.contents = ws.accentColor
        weaponAccentMat.lightingModel = .constant

        weaponLensMat.diffuse.contents = ws.lensColor.withAlphaComponent(0.35)
        weaponLensMat.emission.contents = ws.lensColor
        weaponLensMat.transparency = 0.45
        weaponLensMat.lightingModel = .constant

        mechGauntletMat.diffuse.contents = ms.armorColor
        mechGauntletMat.metalness.contents = 0.65
        mechGauntletMat.roughness.contents = 0.32

        mechCoreMat.diffuse.contents = ms.coreGlowColor
        mechCoreMat.emission.contents = ms.coreGlowColor
        mechCoreMat.lightingModel = .constant

        proOpticHoodNode.isHidden = !att.hasHoloSight
        rightRailNode.isHidden = !att.hasRapidRail
        compensatorNode.isHidden = !att.hasStabilizer
        magazineNode.scale = SCNVector3(1.0, att.hasExtMag ? 1.35 : 1.0, att.hasExtMag ? 1.15 : 1.0)

        maxAmmo = att.magazineCapacity
        if ammo > maxAmmo { ammo = maxAmmo }
        SoundManager.shared.isEnabled = settings.soundEnabled
        SoundManager.shared.masterVolume = Float(settings.soundVolume)
    }

    // MARK: - GameController (External Keyboard & Mouse)

    private func setupGameControllerObservers() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] _ in
            self?.refreshConnectedControllers()
        })
        observers.append(nc.addObserver(forName: .GCMouseDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.refreshConnectedControllers()
        })
        observers.append(nc.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in
            self?.refreshConnectedControllers()
        })
        observers.append(nc.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.refreshConnectedControllers()
        })
        refreshConnectedControllers()
    }

    func refreshConnectedControllers() {
        let mice = GCMouse.mice()
        hasExternalMouse = !mice.isEmpty

        if let mouse = mice.first, mouse !== connectedMouse {
            connectedMouse = mouse
            mouse.mouseInput?.mouseMovedHandler = { [weak self] _, dx, dy in
                guard let self = self else { return }
                self.inputLock.lock()
                self.mouseLookAccumulator.width += CGFloat(dx)
                self.mouseLookAccumulator.height += CGFloat(dy)
                self.inputLock.unlock()
            }
            mouse.mouseInput?.leftButton.valueChangedHandler = { [weak self] _, _, pressed in
                guard let self = self else { return }
                self.inputLock.lock()
                self.mouseFiring = pressed
                self.inputLock.unlock()
            }
            mouse.mouseInput?.rightButton?.valueChangedHandler = { [weak self] _, _, pressed in
                guard let self = self else { return }
                self.inputLock.lock()
                self.mouseADS = pressed
                self.inputLock.unlock()
            }
        } else if mice.isEmpty {
            connectedMouse = nil
            inputLock.lock()
            mouseFiring = false
            mouseADS = false
            inputLock.unlock()
        }

        if let kb = GCKeyboard.coalesced, kb !== connectedKeyboard {
            connectedKeyboard = kb
            kb.keyboardInput?.keyChangedHandler = { [weak self] _, _, keyCode, pressed in
                guard let self = self else { return }
                self.inputLock.lock()
                if pressed {
                    self.pressedKeys.insert(keyCode)
                } else {
                    self.pressedKeys.remove(keyCode)
                }
                self.inputLock.unlock()

                if pressed && keyCode == .escape {
                    DispatchQueue.main.async {
                        if self.phase == .playing {
                            self.pauseGame()
                        } else if self.phase == .paused {
                            self.resumeGame()
                        }
                    }
                } else if pressed && keyCode == .keyR {
                    self.triggerTouchReload()
                }
            }
        }
    }

    // MARK: - Touch Input API (Thread-safe)

    func setTouchMove(_ vector: CGPoint) {
        inputLock.lock()
        touchMoveVector = vector
        inputLock.unlock()
    }

    func addTouchLookDelta(_ delta: CGSize, sensitivity: Float) {
        inputLock.lock()
        touchLookAccumulator.width += delta.width * CGFloat(sensitivity)
        touchLookAccumulator.height += delta.height * CGFloat(sensitivity)
        inputLock.unlock()
    }

    func setTouchFiring(_ firing: Bool) {
        inputLock.lock()
        touchFiring = firing
        inputLock.unlock()
    }

    func triggerTouchJump() {
        inputLock.lock()
        touchJumpQueued = true
        inputLock.unlock()
    }

    func triggerTouchReload() {
        inputLock.lock()
        touchReloadQueued = true
        inputLock.unlock()
    }

    // MARK: - Match Lifecycle

    func startSinglePlayerGame() {
        network.disconnect(sendLeaveEvent: true)
        startMatchInternal(multiplayer: false, coop: false, roomCode: "")
    }

    func startMultiplayerGame(roomCode: String, mode: MultiplayerMode) {
        settings.lastRoomCode = roomCode
        settings.saveNow()
        network.connect(roomCode: roomCode, mode: mode)
        startMatchInternal(multiplayer: true, coop: mode == .coop, roomCode: roomCode)
    }

    private func startMatchInternal(multiplayer: Bool, coop: Bool, roomCode: String) {
        refreshWeaponAndMechAppearance()
        clearAllDynamicEntities()

        let att = currentAttachmentSnapshot()
        maxHealth = 100
        health = 100
        maxAmmo = att.magazineCapacity
        ammo = maxAmmo
        reserveAmmo = 180
        isReloading = false
        reloadProgress = 0
        reloadTimer = 0
        score = 0
        wave = 1
        killsThisMatch = 0
        headshotsThisMatch = 0
        coinsEarnedThisMatch = 0
        isMultiplayerMatch = multiplayer
        isCoopMode = multiplayer && coop
        isDeadInMultiplayer = false
        respawnCountdown = 0
        respawnTimer = 0
        fireCooldown = 0
        recoilPitch = 0
        timeSinceLastHurt = 0
        rewardedEnemyIDs.removeAll()
        stateBroadcastAccumulator = 0
        aiSnapshotAccumulator = 0
        lastFrameTime = 0

        let spawn = multiplayer ? spawnPoints.randomElement()! : SCNVector3(0, 0, 20)
        playerNode.position = SCNVector3(spawn.x, eyeHeight, spawn.z)
        yaw = atan2(spawn.x, spawn.z)
        pitch = 0
        verticalVelocity = 0
        isGrounded = true
        cameraNode.eulerAngles = SCNVector3(0, 0, 0)
        playerNode.eulerAngles = SCNVector3(0, yaw, 0)

        inputLock.lock()
        touchMoveVector = .zero
        touchLookAccumulator = .zero
        touchFiring = false
        touchJumpQueued = false
        touchReloadQueued = false
        mouseLookAccumulator = .zero
        mouseFiring = false
        mouseADS = false
        pressedKeys.removeAll()
        inputLock.unlock()

        networkQueueLock.lock()
        pendingNetworkEvents.removeAll()
        networkQueueLock.unlock()

        DispatchQueue.main.async {
            self.phase = .playing
            if multiplayer {
                let modeLabel = coop ? "双人合作" : "PVP 决斗"
                self.showToast("已进入房间 \(roomCode) · \(modeLabel)", colorHex: "#00F0FF")
            } else {
                self.showToast("波次 1 开始 · 消灭所有 AI", colorHex: "#00F0FF")
            }
        }

        if !multiplayer || coop {
            spawnWave(waveNumber: 1)
        }
    }

    func pauseGame() {
        if phase == .playing {
            phase = .paused
            inputLock.lock()
            touchFiring = false
            mouseFiring = false
            touchMoveVector = .zero
            inputLock.unlock()
        }
    }

    func resumeGame() {
        if phase == .paused {
            lastFrameTime = 0
            phase = .playing
        }
    }

    func returnToMenu() {
        if isMultiplayerMatch {
            network.disconnect(sendLeaveEvent: true)
        }
        clearAllDynamicEntities()
        phase = .menu
        isMultiplayerMatch = false
        isCoopMode = false
        isDeadInMultiplayer = false
        respawnCountdown = 0
    }

    private func clearAllDynamicEntities() {
        for (_, e) in enemies { e.rootNode.removeFromParentNode() }
        enemies.removeAll()
        for (_, rp) in remotePlayers { rp.rootNode.removeFromParentNode() }
        remotePlayers.removeAll()
        for t in tracers { t.node.removeFromParentNode() }
        tracers.removeAll()
        for b in bursts {
            _ = b.update(dt: 10.0)
        }
        bursts.removeAll()
    }

    private func showToast(_ text: String, colorHex: String) {
        toastClearTimer = 2.6
        DispatchQueue.main.async {
            self.toastMessage = text
            self.toastColorHex = colorHex
        }
    }

    private func amICoopHost() -> Bool {
        if !isCoopMode { return !isMultiplayerMatch }
        let peers = network.activePeerIDsSnapshot()
        guard let minPeer = peers.min() else { return true }
        return network.localPlayerID < minPeer
    }

    // MARK: - Wave Spawning

    private func spawnWave(waveNumber: Int) {
        guard !isMultiplayerMatch || amICoopHost() else { return }
        let count = min(10, 3 + waveNumber)
        for i in 0..<count {
            let angle = (Float(i) / Float(count)) * Float.pi * 2.0 + Float.random(in: -0.25...0.25)
            let radius = Float.random(in: 22...39)
            let sx = max(-arenaHalfExtent + 4, min(arenaHalfExtent - 4, sin(angle) * radius))
            let sz = max(-arenaHalfExtent + 4, min(arenaHalfExtent - 4, cos(angle) * radius))
            let isElite = (waveNumber >= 2 && i % 3 == 0)
            let enemy = EnemyEntity(position: SCNVector3(sx, 0, sz), isElite: isElite, wave: waveNumber)
            enemies[enemy.id] = enemy
            enemiesRootNode.addChildNode(enemy.rootNode)
        }
    }

    // MARK: - Frame Loop (SCNSceneRendererDelegate)

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastFrameTime == 0 {
            lastFrameTime = time
            return
        }
        let dt = min(0.05, max(0.001, time - lastFrameTime))
        lastFrameTime = time

        // Update transient FX regardless of pause for smooth fades
        updateEffects(dt: dt)

        // Drain incoming network events strictly on render thread
        drainNetworkEvents()

        guard phase == .playing else { return }

        // Toast decay
        if toastClearTimer > 0 {
            toastClearTimer -= dt
            if toastClearTimer <= 0 {
                DispatchQueue.main.async { self.toastMessage = nil }
            }
        }

        // Hitmarker / hurt flash decay
        if hitmarkerStrength > 0 || hurtFlashStrength > 0 {
            let hm = max(0, hitmarkerStrength - dt * 4.5)
            let hf = max(0, hurtFlashStrength - dt * 2.8)
            DispatchQueue.main.async {
                self.hitmarkerStrength = hm
                self.hurtFlashStrength = hf
            }
        }

        // Multiplayer respawn countdown handling
        if isDeadInMultiplayer {
            respawnTimer -= dt
            let secs = max(1, Int(ceil(respawnTimer)))
            if secs != respawnCountdown {
                DispatchQueue.main.async { self.respawnCountdown = secs }
            }
            if respawnTimer <= 0 {
                performMultiplayerRespawn()
            }
            // Still update remote players & broadcast state so others see we are dead/respawning
            updateRemotePlayers(dt: dt)
            stateBroadcastAccumulator += dt
            if stateBroadcastAccumulator >= 0.05 {
                stateBroadcastAccumulator = 0
                broadcastLocalState(moving: false)
            }
            return
        }

        // Process inputs & movement
        let (isMoving, isSprinting, adsNow, wantsFire) = updatePlayerMovementAndCamera(dt: dt)

        // Reload & shooting
        updateReloadAndWeapon(dt: dt, isMoving: isMoving, isSprinting: isSprinting, adsNow: adsNow, wantsFire: wantsFire)

        // Out-of-combat shield regen
        timeSinceLastHurt += dt
        if timeSinceLastHurt > 4.2 && health < maxHealth {
            let regenHp = min(maxHealth, health + Float(dt) * 14.0)
            health = regenHp
        }

        // Update AI enemies (Singleplayer & Co-op)
        if !isMultiplayerMatch || isCoopMode {
            updateEnemies(dt: dt)
        }

        // Update Remote Players
        if isMultiplayerMatch {
            updateRemotePlayers(dt: dt)
            stateBroadcastAccumulator += dt
            if stateBroadcastAccumulator >= 0.05 {
                stateBroadcastAccumulator = 0
                broadcastLocalState(moving: isMoving)
            }
            if isCoopMode && amICoopHost() {
                aiSnapshotAccumulator += dt
                if aiSnapshotAccumulator >= 0.15 {
                    aiSnapshotAccumulator = 0
                    broadcastAISnapshot()
                }
            }
        }
    }

    private func updatePlayerMovementAndCamera(dt: TimeInterval) -> (Bool, Bool, Bool, Bool) {
        let fdt = Float(dt)

        inputLock.lock()
        let tMove = touchMoveVector
        let tLook = touchLookAccumulator
        touchLookAccumulator = .zero
        let tFire = touchFiring
        let tJump = touchJumpQueued
        touchJumpQueued = false
        let tReload = touchReloadQueued
        touchReloadQueued = false

        let mLook = mouseLookAccumulator
        mouseLookAccumulator = .zero
        let mFire = mouseFiring
        let mADS = mouseADS
        let keys = pressedKeys
        inputLock.unlock()

        if tReload { startReload() }

        // Combine keyboard + touch look deltas
        let mouseSens = Float(settings.mouseSensitivity) * 0.0032
        let touchSens: Float = 0.0068 // already scaled by touchSensitivity
        yaw -= Float(mLook.width) * mouseSens + Float(tLook.width) * touchSens
        pitch += Float(mLook.height) * mouseSens - Float(tLook.height) * touchSens
        pitch = max(-1.32, min(1.32, pitch))

        // Recover recoil smoothly
        recoilPitch = max(0, recoilPitch - fdt * 0.24)
        playerNode.eulerAngles = SCNVector3(0, yaw, 0)
        cameraNode.eulerAngles = SCNVector3(pitch + recoilPitch, 0, 0)

        // Dynamic FOV for ADS / Sprint
        let att = currentAttachmentSnapshot()
        let targetFOV = mADS ? (settings.fieldOfView - att.adsFOVDelta) : settings.fieldOfView
        if let cam = cameraNode.camera {
            cam.fieldOfView = cam.fieldOfView + (CGFloat(targetFOV) - cam.fieldOfView) * min(1.0, CGFloat(dt * 12.0))
        }
        if isADS != mADS {
            DispatchQueue.main.async { self.isADS = mADS }
        }

        // Combine WASD + Joystick movement
        var moveX: Float = Float(tMove.x)
        var moveForward: Float = Float(tMove.y)

        if keys.contains(.keyW) || keys.contains(.upArrow) { moveForward += 1 }
        if keys.contains(.keyS) || keys.contains(.downArrow) { moveForward -= 1 }
        if keys.contains(.keyA) || keys.contains(.leftArrow) { moveX -= 1 }
        if keys.contains(.keyD) || keys.contains(.rightArrow) { moveX += 1 }

        let mag = hypot(moveX, moveForward)
        if mag > 1.0 {
            moveX /= mag
            moveForward /= mag
        }

        let isMoving = mag > 0.08
        let kbSprint = keys.contains(.leftShift) || keys.contains(.rightShift)
        let joySprint = hypot(Float(tMove.x), Float(tMove.y)) > 0.85
        let isSprinting = isMoving && !mADS && (kbSprint || joySprint)
        if isSprintingUI != isSprinting {
            DispatchQueue.main.async { self.isSprintingUI = isSprinting }
        }

        let moveSpeed: Float = isSprinting ? 14.5 : (mADS ? 6.5 : 10.0)
        let sinY = sin(yaw)
        let cosY = cos(yaw)

        // Forward is (-sinY, 0, -cosY), Right is (cosY, 0, -sinY)
        let velX = (-sinY * moveForward + cosY * moveX) * moveSpeed
        let velZ = (-cosY * moveForward - sinY * moveX) * moveSpeed

        var pos = playerNode.position
        let nextX = pos.x + velX * fdt
        if !collidesHorizontally(x: nextX, z: pos.z) {
            pos.x = nextX
        }
        let nextZ = pos.z + velZ * fdt
        if !collidesHorizontally(x: pos.x, z: nextZ) {
            pos.z = nextZ
        }

        // Jump & Gravity
        let wantsJump = tJump || keys.contains(.spacebar)
        if wantsJump && isGrounded {
            verticalVelocity = 11.2
            isGrounded = false
            SoundManager.shared.playJump()
        }

        verticalVelocity -= 28.0 * fdt
        pos.y += verticalVelocity * fdt
        if pos.y <= eyeHeight {
            pos.y = eyeHeight
            verticalVelocity = 0
            isGrounded = true
        }

        // Arena soft clamp
        let maxCoord = arenaHalfExtent - 1.8
        pos.x = max(-maxCoord, min(maxCoord, pos.x))
        pos.z = max(-maxCoord, min(maxCoord, pos.z))
        playerNode.position = pos

        return (isMoving, isSprinting, mADS, tFire || mFire)
    }

    private func collidesHorizontally(x: Float, z: Float) -> Bool {
        for obs in obstacles {
            if x + playerRadius > obs.minX && x - playerRadius < obs.maxX &&
                z + playerRadius > obs.minZ && z - playerRadius < obs.maxZ {
                return true
            }
        }
        return false
    }

    private func updateReloadAndWeapon(dt: TimeInterval, isMoving: Bool, isSprinting: Bool, adsNow: Bool, wantsFire: Bool) {
        let fdt = Float(dt)

        if muzzleFlashTimer > 0 {
            muzzleFlashTimer -= dt
            if muzzleFlashTimer <= 0 {
                muzzleFlashNode.isHidden = true
            }
        }

        if isReloading {
            reloadTimer -= dt
            let prog = max(0.0, min(1.0, 1.0 - reloadTimer / 1.45))
            DispatchQueue.main.async { self.reloadProgress = prog }
            if reloadTimer <= 0 {
                let needed = maxAmmo - ammo
                let taken = min(needed, reserveAmmo)
                ammo += taken
                reserveAmmo -= taken
                isReloading = false
                DispatchQueue.main.async {
                    self.ammo = self.ammo
                    self.reserveAmmo = self.reserveAmmo
                    self.isReloading = false
                    self.reloadProgress = 0
                }
            }
        }

        if fireCooldown > 0 {
            fireCooldown -= dt
        }

        if wantsFire && !isReloading && fireCooldown <= 0 {
            if ammo > 0 {
                fireWeapon()
            } else if reserveAmmo > 0 {
                startReload()
            }
        }

        // Weapon bob, ADS transition & reload tilt
        if isMoving && isGrounded {
            bobTimer += fdt * (isSprinting ? 13.0 : 8.5)
        } else {
            bobTimer += fdt * 1.8
        }
        let bobX = sin(bobTimer) * (isMoving ? 0.014 : 0.002)
        let bobY = abs(cos(bobTimer)) * (isMoving ? 0.016 : 0.002)

        let targetX: Float = adsNow ? 0.0 : 0.30
        let targetY: Float = adsNow ? -0.155 : (isReloading ? -0.44 : -0.25)
        let targetZ: Float = adsNow ? -0.40 : -0.52
        let cur = weaponRootNode.position
        let alpha = min(1.0, fdt * 14.0)
        weaponRootNode.position = SCNVector3(
            cur.x + ((targetX + bobX) - cur.x) * alpha,
            cur.y + ((targetY + bobY) - cur.y) * alpha,
            cur.z + (targetZ - cur.z) * alpha
        )
        weaponRootNode.eulerAngles.x = isReloading ? -0.65 : (recoilPitch * 1.6)
        weaponRootNode.eulerAngles.z = isSprinting ? 0.16 : 0.0
    }

    private func startReload() {
        guard !isReloading, ammo < maxAmmo, reserveAmmo > 0 else { return }
        isReloading = true
        reloadTimer = 1.45
        SoundManager.shared.playReload()
        DispatchQueue.main.async {
            self.isReloading = true
            self.reloadProgress = 0
        }
    }

    private func fireWeapon() {
        let att = currentAttachmentSnapshot()
        fireCooldown = att.fireInterval
        ammo -= 1
        DispatchQueue.main.async { self.ammo = self.ammo }

        SoundManager.shared.playShot()
        recoilPitch = min(0.11, recoilPitch + 0.022 * att.recoilFactor)
        weaponRootNode.position.z += 0.075

        muzzleFlashNode.isHidden = false
        muzzleFlashNode.eulerAngles.z = Float.random(in: 0...Float.pi)
        muzzleFlashTimer = 0.045

        // Compute ray in world coordinates straight through camera center
        let camOrigin = cameraNode.worldPosition
        let forwardLocal = SCNVector3(0, 0, -100)
        let rayEnd = cameraNode.convertPosition(forwardLocal, to: nil)

        var hitPoint = rayEnd
        var hitEnemyID: String? = nil
        var hitRemoteID: String? = nil
        var isHeadshot = false

        let hits = scene.rootNode.hitTestWithSegment(from: camOrigin, to: rayEnd, options: [
            SCNHitTestOption.searchMode.rawValue: SCNHitTestSearchMode.closest.rawValue,
            SCNHitTestOption.ignoreHiddenNodes.rawValue: true
        ])

        for hit in hits {
            let name = hit.node.name ?? ""
            if name.isEmpty { continue }
            hitPoint = hit.worldCoordinates
            if name.hasPrefix("REMOTE_") {
                let parts = name.split(separator: "_")
                if parts.count >= 3 {
                    hitRemoteID = String(parts[1])
                    isHeadshot = (parts[2] == "HEAD")
                }
                break
            } else if name.hasPrefix("ENEMY_") {
                let parts = name.split(separator: "_")
                if parts.count >= 3 {
                    hitEnemyID = String(parts[1])
                    isHeadshot = (parts[2] == "HEAD")
                }
                break
            } else if name.hasPrefix("ARENA_") {
                break
            }
        }

        let muzzlePos = muzzlePointNode.worldPosition
        let tracerColor = settings.currentWeaponSkin.accentColor
        spawnTracer(from: muzzlePos, to: hitPoint, color: tracerColor)
        spawnBurst(at: hitPoint, color: hitEnemyID != nil || hitRemoteID != nil ? UIColor(hex: "#FFB800") : tracerColor, count: 6)

        if isMultiplayerMatch {
            network.broadcast(event: "shoot", payload: [
                "id": network.localPlayerID,
                "ox": muzzlePos.x, "oy": muzzlePos.y, "oz": muzzlePos.z,
                "tx": hitPoint.x, "ty": hitPoint.y, "tz": hitPoint.z,
                "ws": settings.equippedWeaponSkinID
            ])
        }

        // Hit Remote Player (PVP Duel only — friendly fire disabled in Co-op!)
        if let rid = hitRemoteID, isMultiplayerMatch, !isCoopMode {
            let dmg: Float = isHeadshot ? 48 : 24
            triggerHitmarker(isHeadshot: isHeadshot)
            network.broadcast(event: "hit", payload: [
                "id": network.localPlayerID,
                "target": rid,
                "dmg": dmg,
                "headshot": isHeadshot,
                "shooterName": settings.sanitizedPlayerName()
            ])
            if let rp = remotePlayers[rid] {
                let predictedHp = max(0, rp.hp - dmg)
                rp.updateHealthBar(hp: predictedHp, maxHp: rp.maxHp)
            }
        }

        // Hit AI Enemy
        if let eid = hitEnemyID, let enemy = enemies[eid], !enemy.isDead {
            let dmg: Float = isHeadshot ? 58 : 28
            triggerHitmarker(isHeadshot: isHeadshot)

            if isCoopMode && !amICoopHost() {
                // Non-host sends damage to Co-op host for authoritative resolution
                network.broadcast(event: "ai_hit", payload: [
                    "id": network.localPlayerID,
                    "enemyId": eid,
                    "dmg": dmg,
                    "headshot": isHeadshot,
                    "killerName": settings.sanitizedPlayerName()
                ])
            } else {
                damageEnemy(enemy, dmg: dmg, headshot: isHeadshot, killerID: network.localPlayerID, killerName: settings.sanitizedPlayerName())
            }
        }
    }

    private func triggerHitmarker(isHeadshot: Bool) {
        if isHeadshot {
            SoundManager.shared.playHeadshot()
        } else {
            SoundManager.shared.playHit()
        }
        DispatchQueue.main.async {
            self.hitmarkerIsHeadshot = isHeadshot
            self.hitmarkerStrength = 1.0
        }
    }

    private func spawnTracer(from start: SCNVector3, to end: SCNVector3, color: UIColor) {
        let tracer = BulletTracer(from: start, to: end, color: color)
        effectsNode.addChildNode(tracer.node)
        tracers.append(tracer)
    }

    private func spawnBurst(at position: SCNVector3, color: UIColor, count: Int = 8) {
        bursts.append(ParticleBurst(parent: effectsNode, position: position, color: color, count: count))
    }

    private func updateEffects(dt: TimeInterval) {
        tracers.removeAll { $0.update(dt: dt) }
        bursts.removeAll { $0.update(dt: dt) }
    }

    // MARK: - AI Simulation & Co-op Sync

    private func updateEnemies(dt: TimeInterval) {
        let fdt = Float(dt)
        let isHost = amICoopHost()

        if !isHost {
            for (_, enemy) in enemies {
                enemy.applyReplicaInterpolation(dt: dt)
            }
            return
        }

        // Gather all alive player positions (local + active Co-op peers)
        var targets: [(id: String, pos: SCNVector3)] = []
        if !isDeadInMultiplayer {
            targets.append((network.localPlayerID, SCNVector3(playerNode.position.x, 0, playerNode.position.z)))
        }
        if isCoopMode {
            for (pid, rp) in remotePlayers where rp.alive {
                targets.append((pid, rp.targetPosition))
            }
        }

        for (_, enemy) in enemies where !enemy.isDead {
            guard let closest = targets.min(by: {
                hypot($0.pos.x - enemy.rootNode.position.x, $0.pos.z - enemy.rootNode.position.z) <
                hypot($1.pos.x - enemy.rootNode.position.x, $1.pos.z - enemy.rootNode.position.z)
            }) else { continue }

            let ePos = enemy.rootNode.position
            let dx = closest.pos.x - ePos.x
            let dz = closest.pos.z - ePos.z
            let dist = hypot(dx, dz)

            // Face target (model faces -Z, so yaw = atan2(-dx, -dz))
            enemy.rootNode.eulerAngles.y = atan2(-dx, -dz)

            var moving = false
            if dist > 11.0 {
                let nx = ePos.x + (dx / dist) * enemy.speed * fdt
                let nz = ePos.z + (dz / dist) * enemy.speed * fdt
                if !isBlockedForEnemy(x: nx, z: nz) {
                    enemy.rootNode.position = SCNVector3(nx, 0, nz)
                    moving = true
                } else if !isBlockedForEnemy(x: nx, z: ePos.z) {
                    enemy.rootNode.position = SCNVector3(nx, 0, ePos.z)
                    moving = true
                } else if !isBlockedForEnemy(x: ePos.x, z: nz) {
                    enemy.rootNode.position = SCNVector3(ePos.x, 0, nz)
                    moving = true
                }
            }
            enemy.animateLegs(dt: dt, moving: moving)

            enemy.attackTimer -= dt
            if enemy.attackTimer <= 0 && dist < 44.0 {
                enemy.attackTimer = enemy.shootCooldown
                let muzzle = enemy.muzzleWorldPosition
                let endPos = SCNVector3(closest.pos.x, 1.8, closest.pos.z)
                spawnTracer(from: muzzle, to: endPos, color: enemy.isElite ? UIColor(hex: "#D946EF") : UIColor(hex: "#FF3B30"))
                playSpatialSoundFrom(position: muzzle, isEnemy: true)

                let dmg: Float = enemy.isElite ? 14 : 8
                if isCoopMode {
                    network.broadcast(event: "ai_shoot", payload: [
                        "id": network.localPlayerID,
                        "ox": muzzle.x, "oy": muzzle.y, "oz": muzzle.z,
                        "tx": endPos.x, "ty": endPos.y, "tz": endPos.z,
                        "elite": enemy.isElite
                    ])
                }

                if closest.id == network.localPlayerID {
                    applyDamageToLocalPlayer(dmg: dmg, attackerID: nil, attackerName: "AI", headshot: false)
                } else if isCoopMode {
                    network.broadcast(event: "hit", payload: [
                        "id": network.localPlayerID,
                        "target": closest.id,
                        "dmg": dmg,
                        "headshot": false,
                        "shooterName": enemy.isElite ? "精英 AI" : "突击 AI"
                    ])
                }
            }
        }

        // Next wave progression
        if enemies.isEmpty {
            wavePendingTimer += dt
            if wavePendingTimer >= 1.8 {
                wavePendingTimer = 0
                wave += 1
                let bonus = 40 + wave * 10
                coinsEarnedThisMatch += bonus
                DispatchQueue.main.async {
                    self.wave = self.wave
                    self.coinsEarnedThisMatch = self.coinsEarnedThisMatch
                    self.settings.addReward(coins: bonus, xp: 60)
                    self.showToast("波次 \(self.wave) 开始 · 通关奖励 +\(bonus) 金币", colorHex: "#00E676")
                }
                spawnWave(waveNumber: wave)
            }
        }
    }

    private func isBlockedForEnemy(x: Float, z: Float) -> Bool {
        for obs in obstacles {
            if x + 0.7 > obs.minX && x - 0.7 < obs.maxX && z + 0.7 > obs.minZ && z - 0.7 < obs.maxZ {
                return true
            }
        }
        return false
    }

    private func damageEnemy(_ enemy: EnemyEntity, dmg: Float, headshot: Bool, killerID: String, killerName: String) {
        guard !enemy.isDead else { return }
        enemy.hp -= dmg
        enemy.updateHealthVisual()
        if enemy.hp <= 0 {
            enemy.isDead = true
            let deathPos = enemy.rootNode.position
            spawnBurst(at: SCNVector3(deathPos.x, 1.5, deathPos.z), color: UIColor(hex: "#FF3B30"), count: 14)
            enemy.rootNode.removeFromParentNode()
            enemies.removeValue(forKey: enemy.id)

            let coins = enemy.isElite ? 60 : 25
            let xp = enemy.isElite ? 55 : 25
            let pts = (enemy.isElite ? 250 : 100) + (headshot ? 50 : 0)

            if isCoopMode {
                network.broadcast(event: "ai_kill", payload: [
                    "id": network.localPlayerID,
                    "enemyId": enemy.id,
                    "killerId": killerID,
                    "killerName": killerName,
                    "headshot": headshot,
                    "coins": coins,
                    "xp": xp,
                    "pts": pts
                ])
            }
            handleEnemyKillReward(enemyID: enemy.id, killerID: killerID, killerName: killerName, headshot: headshot, coins: coins, xp: xp, pts: pts)
        }
    }

    private func handleEnemyKillReward(enemyID: String, killerID: String, killerName: String, headshot: Bool, coins: Int, xp: Int, pts: Int) {
        guard !rewardedEnemyIDs.contains(enemyID) else { return }
        rewardedEnemyIDs.insert(enemyID)

        if killerID == network.localPlayerID {
            SoundManager.shared.playKill()
            score += pts
            killsThisMatch += 1
            if headshot { headshotsThisMatch += 1 }
            coinsEarnedThisMatch += coins
            reserveAmmo = min(240, reserveAmmo + 12)
            DispatchQueue.main.async {
                self.score = self.score
                self.killsThisMatch = self.killsThisMatch
                self.headshotsThisMatch = self.headshotsThisMatch
                self.coinsEarnedThisMatch = self.coinsEarnedThisMatch
                self.reserveAmmo = self.reserveAmmo
                self.settings.addReward(coins: coins, xp: xp, kills: 1)
                self.settings.recordHighScore(self.score)
                self.showToast((headshot ? "爆头击杀！+" : "击杀 AI！+") + "\(coins) 金币", colorHex: "#FFB800")
            }
        } else if isCoopMode {
            let assistCoins = max(10, coins / 2)
            coinsEarnedThisMatch += assistCoins
            score += pts / 2
            DispatchQueue.main.async {
                self.score = self.score
                self.coinsEarnedThisMatch = self.coinsEarnedThisMatch
                self.settings.addReward(coins: assistCoins, xp: xp / 2)
                self.showToast("队友 \(killerName) 击杀 AI · 协助 +\(assistCoins) 金币", colorHex: "#00E676")
            }
        }
    }

    // MARK: - Local Player Damage & Respawn

    private func applyDamageToLocalPlayer(dmg: Float, attackerID: String?, attackerName: String, headshot: Bool) {
        guard !isDeadInMultiplayer && phase == .playing else { return }
        health = max(0, health - dmg)
        timeSinceLastHurt = 0
        SoundManager.shared.playHurt()
        DispatchQueue.main.async {
            self.health = self.health
            self.hurtFlashStrength = 0.85
        }

        if health <= 0 {
            if isMultiplayerMatch {
                isDeadInMultiplayer = true
                respawnTimer = 3.0
                DispatchQueue.main.async {
                    self.isDeadInMultiplayer = true
                    self.respawnCountdown = 3
                    self.showToast("被 \(attackerName) 击倒！3秒后安全区重生", colorHex: "#FF2A55")
                }
                if let aid = attackerID, !isCoopMode {
                    network.broadcast(event: "kill", payload: [
                        "id": network.localPlayerID,
                        "killerId": aid,
                        "victimName": settings.sanitizedPlayerName(),
                        "headshot": headshot
                    ])
                }
                broadcastLocalState(moving: false)
            } else {
                DispatchQueue.main.async {
                    self.settings.recordHighScore(self.score)
                    self.phase = .gameOver
                }
            }
        }
    }

    private func performMultiplayerRespawn() {
        let bestSpawn = spawnPoints.max(by: { a, b in
            let distA = remotePlayers.values.filter { $0.alive }.map { hypot($0.rootNode.position.x - a.x, $0.rootNode.position.z - a.z) }.min() ?? 99
            let distB = remotePlayers.values.filter { $0.alive }.map { hypot($0.rootNode.position.x - b.x, $0.rootNode.position.z - b.z) }.min() ?? 99
            return distA < distB
        }) ?? spawnPoints[0]

        playerNode.position = SCNVector3(bestSpawn.x, eyeHeight, bestSpawn.z)
        yaw = atan2(bestSpawn.x, bestSpawn.z)
        pitch = 0
        verticalVelocity = 0
        isGrounded = true
        health = maxHealth
        ammo = maxAmmo
        reserveAmmo = 180
        isReloading = false
        isDeadInMultiplayer = false
        respawnCountdown = 0

        DispatchQueue.main.async {
            self.health = self.maxHealth
            self.ammo = self.maxAmmo
            self.reserveAmmo = 180
            self.isReloading = false
            self.isDeadInMultiplayer = false
            self.respawnCountdown = 0
            self.showToast("已于安全区重生！", colorHex: "#00E676")
        }
        broadcastLocalState(moving: false)
    }

    // MARK: - Remote Players & Spatial Sound

    private func updateRemotePlayers(dt: TimeInterval) {
        let now = Date().timeIntervalSince1970
        var expired: [String] = []
        for (id, rp) in remotePlayers {
            if now - rp.lastUpdateTime > 6.5 {
                expired.append(id)
                continue
            }
            rp.update(dt: dt)
        }
        for id in expired {
            remotePlayers[id]?.rootNode.removeFromParentNode()
            remotePlayers.removeValue(forKey: id)
        }
    }

    private func playSpatialSoundFrom(position: SCNVector3, isEnemy: Bool) {
        let p = playerNode.position
        let dx = position.x - p.x
        let dy = position.y - p.y
        let dz = position.z - p.z
        let dist = sqrt(dx * dx + dy * dy + dz * dz)

        // Camera right vector is (cos(yaw), 0, -sin(yaw))
        let rx = cos(yaw)
        let rz = -sin(yaw)
        let horizDist = max(0.01, hypot(dx, dz))
        let pan = ((dx * rx + dz * rz) / horizDist)
        SoundManager.shared.playSpatialShot(distance: dist, pan: pan, isEnemy: isEnemy)
    }

    // MARK: - Network Broadcast & Receive

    private func broadcastLocalState(moving: Bool) {
        let pos = playerNode.position
        let groundY = max(0, pos.y - eyeHeight)
        network.broadcast(event: "state", payload: [
            "id": network.localPlayerID,
            "x": pos.x,
            "y": groundY,
            "z": pos.z,
            "yaw": yaw,
            "pitch": pitch,
            "hp": health,
            "maxHp": maxHealth,
            "alive": !isDeadInMultiplayer,
            "moving": moving,
            "name": settings.sanitizedPlayerName(),
            "ws": settings.equippedWeaponSkinID,
            "ms": settings.equippedMechSkinID
        ])
    }

    private func broadcastAISnapshot() {
        var list: [[String: Any]] = []
        list.reserveCapacity(enemies.count)
        for (_, enemy) in enemies where !enemy.isDead {
            list.append([
                "id": enemy.id,
                "x": enemy.rootNode.position.x,
                "z": enemy.rootNode.position.z,
                "yaw": enemy.rootNode.eulerAngles.y,
                "hp": enemy.hp,
                "maxHp": enemy.maxHp,
                "elite": enemy.isElite
            ])
        }
        network.broadcast(event: "ai_snapshot", payload: [
            "id": network.localPlayerID,
            "wave": wave,
            "enemies": list
        ])
    }

    private func drainNetworkEvents() {
        networkQueueLock.lock()
        let events = pendingNetworkEvents
        pendingNetworkEvents.removeAll()
        networkQueueLock.unlock()

        for (event, payload) in events {
            handleNetworkEvent(event, payload: payload)
        }
    }

    private func handleNetworkEvent(_ event: String, payload: [String: Any]) {
        switch event {
        case "state":
            guard let id = payload["id"] as? String, id != network.localPlayerID else { return }
            let x = NetworkManager.asFloat(payload["x"]) ?? 0
            let y = NetworkManager.asFloat(payload["y"]) ?? 0
            let z = NetworkManager.asFloat(payload["z"]) ?? 0
            let rYaw = NetworkManager.asFloat(payload["yaw"]) ?? 0
            let rPitch = NetworkManager.asFloat(payload["pitch"]) ?? 0
            let rHp = NetworkManager.asFloat(payload["hp"]) ?? 100
            let rMaxHp = NetworkManager.asFloat(payload["maxHp"]) ?? 100
            let rAlive = NetworkManager.asBool(payload["alive"]) ?? (rHp > 0)
            let rMoving = NetworkManager.asBool(payload["moving"]) ?? false
            let rName = payload["name"] as? String ?? "PLAYER"
            let ws = payload["ws"] as? String ?? "default_neon"
            let ms = payload["ms"] as? String ?? "default_cobalt"

            if let rp = remotePlayers[id] {
                rp.targetPosition = SCNVector3(x, y, z)
                rp.targetYaw = rYaw
                rp.targetPitch = rPitch
                rp.alive = rAlive
                rp.isMoving = rMoving
                rp.lastUpdateTime = Date().timeIntervalSince1970
                rp.updateName(rName)
                rp.applySkins(weaponSkinID: ws, mechSkinID: ms)
                rp.updateHealthBar(hp: rHp, maxHp: rMaxHp)
            } else {
                let rp = RemotePlayerEntity(id: id, name: rName, position: SCNVector3(x, y, z), weaponSkinID: ws, mechSkinID: ms)
                rp.targetYaw = rYaw
                rp.alive = rAlive
                rp.updateHealthBar(hp: rHp, maxHp: rMaxHp)
                remotePlayers[id] = rp
                remotePlayersRootNode.addChildNode(rp.rootNode)
                showToast("玩家 \(rName) 已加入战局！", colorHex: "#00F0FF")
            }

        case "leave":
            if let id = payload["id"] as? String, let rp = remotePlayers.removeValue(forKey: id) {
                let name = rp.playerName
                rp.rootNode.removeFromParentNode()
                showToast("玩家 \(name) 已离开房间", colorHex: "#FFB800")
            }

        case "shoot":
            let ox = NetworkManager.asFloat(payload["ox"]) ?? 0
            let oy = NetworkManager.asFloat(payload["oy"]) ?? 1.8
            let oz = NetworkManager.asFloat(payload["oz"]) ?? 0
            let tx = NetworkManager.asFloat(payload["tx"]) ?? 0
            let ty = NetworkManager.asFloat(payload["ty"]) ?? 1.8
            let tz = NetworkManager.asFloat(payload["tz"]) ?? 0
            let ws = payload["ws"] as? String ?? "default_neon"
            let origin = SCNVector3(ox, oy, oz)
            let target = SCNVector3(tx, ty, tz)
            let color = WeaponSkin.find(id: ws).accentColor
            spawnTracer(from: origin, to: target, color: color)
            spawnBurst(at: target, color: color, count: 5)
            playSpatialSoundFrom(position: origin, isEnemy: false)

        case "hit":
            guard let targetID = payload["target"] as? String, targetID == network.localPlayerID else { return }
            let dmg = NetworkManager.asFloat(payload["dmg"]) ?? 20
            let hs = NetworkManager.asBool(payload["headshot"]) ?? false
            let shooterID = payload["id"] as? String
            let shooterName = payload["shooterName"] as? String ?? "对手"
            applyDamageToLocalPlayer(dmg: dmg, attackerID: shooterID, attackerName: shooterName, headshot: hs)

        case "kill":
            guard let killerID = payload["killerId"] as? String, killerID == network.localPlayerID else { return }
            let victimName = payload["victimName"] as? String ?? "对手"
            let hs = NetworkManager.asBool(payload["headshot"]) ?? false
            let coins = hs ? 130 : 100
            let xp = hs ? 110 : 80
            SoundManager.shared.playKill()
            score += hs ? 350 : 250
            killsThisMatch += 1
            if hs { headshotsThisMatch += 1 }
            coinsEarnedThisMatch += coins
            DispatchQueue.main.async {
                self.score = self.score
                self.killsThisMatch = self.killsThisMatch
                self.headshotsThisMatch = self.headshotsThisMatch
                self.coinsEarnedThisMatch = self.coinsEarnedThisMatch
                self.settings.addReward(coins: coins, xp: xp, kills: 1, win: true)
                self.settings.recordHighScore(self.score)
                self.showToast((hs ? "爆头击杀 \(victimName)！+" : "击杀 \(victimName)！+") + "\(coins) 金币", colorHex: "#FFB800")
            }

        case "ai_snapshot":
            guard isCoopMode, !amICoopHost() else { return }
            if let w = NetworkManager.asInt(payload["wave"]), w != wave {
                wave = w
                DispatchQueue.main.async { self.wave = w }
            }
            guard let list = payload["enemies"] as? [[String: Any]] else { return }
            var seen = Set<String>()
            for item in list {
                guard let eid = item["id"] as? String else { continue }
                seen.insert(eid)
                let ex = NetworkManager.asFloat(item["x"]) ?? 0
                let ez = NetworkManager.asFloat(item["z"]) ?? 0
                let eyaw = NetworkManager.asFloat(item["yaw"]) ?? 0
                let ehp = NetworkManager.asFloat(item["hp"]) ?? 100
                let elite = NetworkManager.asBool(item["elite"]) ?? false

                if let existing = enemies[eid] {
                    existing.replicaTargetPos = SCNVector3(ex, 0, ez)
                    existing.replicaTargetYaw = eyaw
                    existing.hp = ehp
                    existing.updateHealthVisual()
                } else {
                    let e = EnemyEntity(id: eid, position: SCNVector3(ex, 0, ez), isElite: elite, wave: wave)
                    e.hp = ehp
                    e.replicaTargetPos = SCNVector3(ex, 0, ez)
                    e.replicaTargetYaw = eyaw
                    e.updateHealthVisual()
                    enemies[eid] = e
                    enemiesRootNode.addChildNode(e.rootNode)
                }
            }
            let staleIDs = enemies.keys.filter { !seen.contains($0) }
            for sid in staleIDs {
                enemies[sid]?.rootNode.removeFromParentNode()
                enemies.removeValue(forKey: sid)
            }

        case "ai_hit":
            guard isCoopMode, amICoopHost() else { return }
            guard let eid = payload["enemyId"] as? String, let enemy = enemies[eid] else { return }
            let dmg = NetworkManager.asFloat(payload["dmg"]) ?? 28
            let hs = NetworkManager.asBool(payload["headshot"]) ?? false
            let killerID = payload["id"] as? String ?? ""
            let killerName = payload["killerName"] as? String ?? "队友"
            damageEnemy(enemy, dmg: dmg, headshot: hs, killerID: killerID, killerName: killerName)

        case "ai_kill":
            guard isCoopMode else { return }
            guard let eid = payload["enemyId"] as? String else { return }
            if let existing = enemies.removeValue(forKey: eid) {
                spawnBurst(at: SCNVector3(existing.rootNode.position.x, 1.5, existing.rootNode.position.z), color: UIColor(hex: "#FF3B30"), count: 12)
                existing.rootNode.removeFromParentNode()
            }
            let killerID = payload["killerId"] as? String ?? ""
            let killerName = payload["killerName"] as? String ?? "队友"
            let hs = NetworkManager.asBool(payload["headshot"]) ?? false
            let coins = NetworkManager.asInt(payload["coins"]) ?? 25
            let xp = NetworkManager.asInt(payload["xp"]) ?? 25
            let pts = NetworkManager.asInt(payload["pts"]) ?? 100
            handleEnemyKillReward(enemyID: eid, killerID: killerID, killerName: killerName, headshot: hs, coins: coins, xp: xp, pts: pts)

        case "ai_shoot":
            guard isCoopMode else { return }
            let ox = NetworkManager.asFloat(payload["ox"]) ?? 0
            let oy = NetworkManager.asFloat(payload["oy"]) ?? 1.6
            let oz = NetworkManager.asFloat(payload["oz"]) ?? 0
            let tx = NetworkManager.asFloat(payload["tx"]) ?? 0
            let ty = NetworkManager.asFloat(payload["ty"]) ?? 1.6
            let tz = NetworkManager.asFloat(payload["tz"]) ?? 0
            let elite = NetworkManager.asBool(payload["elite"]) ?? false
            let origin = SCNVector3(ox, oy, oz)
            spawnTracer(from: origin, to: SCNVector3(tx, ty, tz), color: elite ? UIColor(hex: "#D946EF") : UIColor(hex: "#FF3B30"))
            playSpatialSoundFrom(position: origin, isEnemy: true)

        default:
            break
        }
    }
}
