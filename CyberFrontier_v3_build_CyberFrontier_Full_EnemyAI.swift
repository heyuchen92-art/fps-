import SceneKit
import UIKit

struct ObstacleData {
    let center: SCNVector3
    let halfExtents: SCNVector3 // half width (x), half height (y), half depth (z)

    var minX: Float { center.x - halfExtents.x }
    var maxX: Float { center.x + halfExtents.x }
    var minZ: Float { center.z - halfExtents.z }
    var maxZ: Float { center.z + halfExtents.z }
    var topY: Float { center.y + halfExtents.y }
}

final class BulletTracer {
    let node: SCNNode
    private var lifetime: TimeInterval = 0
    private let maxLifetime: TimeInterval = 0.13
    private let material: SCNMaterial

    init(from start: SCNVector3, to end: SCNVector3, color: UIColor, radius: CGFloat = 0.032) {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let dz = end.z - start.z
        let dist = sqrt(dx * dx + dy * dy + dz * dz)

        let mat = SCNMaterial()
        mat.diffuse.contents = color
        mat.emission.contents = color
        mat.lightingModel = .constant
        self.material = mat

        let cyl = SCNCylinder(radius: radius, height: CGFloat(max(0.05, dist)))
        cyl.radialSegmentCount = 6
        cyl.materials = [mat]

        let n = SCNNode(geometry: cyl)
        n.position = SCNVector3((start.x + end.x) * 0.5, (start.y + end.y) * 0.5, (start.z + end.z) * 0.5)
        n.castsShadow = false

        // Align cylinder local +Y axis to (end - start)
        if dist > 0.001 {
            let dir = SCNVector3(dx / dist, dy / dist, dz / dist)
            let up = SCNVector3(0, 1, 0)
            let dotVal = max(-1.0, min(1.0, up.x * dir.x + up.y * dir.y + up.z * dir.z))
            if dotVal < -0.999 {
                n.rotation = SCNVector4(1, 0, 0, Float.pi)
            } else {
                let axis = SCNVector3(
                    up.y * dir.z - up.z * dir.y,
                    up.z * dir.x - up.x * dir.z,
                    up.x * dir.y - up.y * dir.x
                )
                let angle = acos(dotVal)
                let axisLen = sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z)
                if axisLen > 0.0001 {
                    n.rotation = SCNVector4(axis.x / axisLen, axis.y / axisLen, axis.z / axisLen, angle)
                }
            }
        }
        self.node = n
    }

    /// Returns true when expired and ready for removal.
    func update(dt: TimeInterval) -> Bool {
        lifetime += dt
        let progress = max(0.0, min(1.0, lifetime / maxLifetime))
        material.transparency = CGFloat(1.0 - progress)
        if lifetime >= maxLifetime {
            node.removeFromParentNode()
            return true
        }
        return false
    }
}

final class ParticleBurst {
    private struct Piece {
        let node: SCNNode
        var velocity: SCNVector3
    }

    private var pieces: [Piece] = []
    private var life: TimeInterval = 0
    private let maxLife: TimeInterval
    private let sharedMat: SCNMaterial

    init(parent: SCNNode, position: SCNVector3, color: UIColor, count: Int = 8, speed: Float = 8.0, maxLife: TimeInterval = 0.35) {
        self.maxLife = maxLife
        let mat = SCNMaterial()
        mat.diffuse.contents = color
        mat.emission.contents = color
        mat.lightingModel = .constant
        self.sharedMat = mat

        let box = SCNBox(width: 0.11, height: 0.11, length: 0.11, chamferRadius: 0.02)
        box.materials = [mat]

        for _ in 0..<count {
            let n = SCNNode(geometry: box)
            n.position = position
            n.castsShadow = false
            parent.addChildNode(n)
            let v = SCNVector3(
                Float.random(in: -speed...speed),
                Float.random(in: 1.5...speed),
                Float.random(in: -speed...speed)
            )
            pieces.append(Piece(node: n, velocity: v))
        }
    }

    func update(dt: TimeInterval) -> Bool {
        life += dt
        let fdt = Float(dt)
        let progress = Float(min(1.0, life / maxLife))
        sharedMat.transparency = CGFloat(1.0 - progress)
        let s = max(0.1, 1.0 - progress * 0.7)

        for i in pieces.indices {
            pieces[i].velocity.y -= 14.0 * fdt
            let p = pieces[i].node.position
            let v = pieces[i].velocity
            pieces[i].node.position = SCNVector3(p.x + v.x * fdt, p.y + v.y * fdt, p.z + v.z * fdt)
            pieces[i].node.scale = SCNVector3(s, s, s)
        }

        if life >= maxLife {
            for piece in pieces {
                piece.node.removeFromParentNode()
            }
            pieces.removeAll()
            return true
        }
        return false
    }
}

private func shortestAngleLerp(current: Float, target: Float, t: Float) -> Float {
    var diff = (target - current).truncatingRemainder(dividingBy: Float.pi * 2.0)
    if diff > Float.pi { diff -= Float.pi * 2.0 }
    if diff < -Float.pi { diff += Float.pi * 2.0 }
    return current + diff * t
}

/// Multi-part cyber mech warrior representing a remote multiplayer player (faces -Z).
final class RemotePlayerEntity {
    let id: String
    let rootNode = SCNNode()

    private let leftLegPivot = SCNNode()
    private let rightLegPivot = SCNNode()
    private let rifleMuzzleNode = SCNNode()
    private let hpBarFill: SCNNode
    private let hpMat: SCNMaterial
    private let nameTextNode: SCNNode
    private let nameTextGeo: SCNText
    private let billboardNode = SCNNode()

    private let armorMat = SCNMaterial()
    private let trimMat = SCNMaterial()
    private let coreMat = SCNMaterial()
    private let visorMat = SCNMaterial()
    private let weaponBodyMat = SCNMaterial()
    private let weaponAccentMat = SCNMaterial()

    var playerName: String
    var hp: Float = 100
    var maxHp: Float = 100
    var alive: Bool = true
    var currentWeaponSkinID: String = ""
    var currentMechSkinID: String = ""

    var targetPosition: SCNVector3
    var targetYaw: Float = 0
    var targetPitch: Float = 0
    var isMoving: Bool = false
    var lastUpdateTime: TimeInterval = Date().timeIntervalSince1970
    private var walkPhase: Float = 0

    var muzzleWorldPosition: SCNVector3 {
        rifleMuzzleNode.worldPosition
    }

    init(id: String, name: String, position: SCNVector3, weaponSkinID: String, mechSkinID: String) {
        self.id = id
        self.playerName = name
        self.targetPosition = position
        self.rootNode.position = position

        // Leg pivots (feet touch y = 0)
        leftLegPivot.position = SCNVector3(-0.22, 0.96, 0)
        rightLegPivot.position = SCNVector3(0.22, 0.96, 0)
        rootNode.addChildNode(leftLegPivot)
        rootNode.addChildNode(rightLegPivot)

        let legGeo = SCNBox(width: 0.28, height: 0.92, length: 0.30, chamferRadius: 0.04)
        legGeo.materials = [trimMat]
        let bootGeo = SCNBox(width: 0.30, height: 0.16, length: 0.42, chamferRadius: 0.03)
        bootGeo.materials = [armorMat]

        for pivot in [leftLegPivot, rightLegPivot] {
            let leg = SCNNode(geometry: legGeo)
            leg.position = SCNVector3(0, -0.46, 0)
            leg.name = "REMOTE_\(id)_BODY"
            pivot.addChildNode(leg)

            let boot = SCNNode(geometry: bootGeo)
            boot.position = SCNVector3(0, -0.88, -0.05)
            boot.name = "REMOTE_\(id)_BODY"
            pivot.addChildNode(boot)
        }

        // Torso
        let torsoGeo = SCNBox(width: 0.86, height: 0.98, length: 0.56, chamferRadius: 0.07)
        torsoGeo.materials = [armorMat]
        let torso = SCNNode(geometry: torsoGeo)
        torso.position = SCNVector3(0, 1.46, 0)
        torso.name = "REMOTE_\(id)_BODY"
        rootNode.addChildNode(torso)

        // Glowing chest core facing -Z
        let coreGeo = SCNCylinder(radius: 0.14, height: 0.08)
        coreGeo.materials = [coreMat]
        let core = SCNNode(geometry: coreGeo)
        core.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        core.position = SCNVector3(0, 1.54, -0.28)
        core.name = "REMOTE_\(id)_BODY"
        rootNode.addChildNode(core)

        // Shoulder pauldrons
        let pauldronGeo = SCNBox(width: 0.36, height: 0.32, length: 0.48, chamferRadius: 0.06)
        pauldronGeo.materials = [armorMat]
        for side: Float in [-1, 1] {
            let p = SCNNode(geometry: pauldronGeo)
            p.position = SCNVector3(side * 0.56, 1.78, 0)
            p.name = "REMOTE_\(id)_BODY"
            rootNode.addChildNode(p)
        }

        // Arms & Rifle pointing forward along -Z
        let armGeo = SCNBox(width: 0.22, height: 0.62, length: 0.24, chamferRadius: 0.04)
        armGeo.materials = [trimMat]
        let leftArm = SCNNode(geometry: armGeo)
        leftArm.position = SCNVector3(-0.56, 1.38, -0.10)
        leftArm.eulerAngles = SCNVector3(0.45, 0, 0)
        leftArm.name = "REMOTE_\(id)_BODY"
        rootNode.addChildNode(leftArm)

        let rightArm = SCNNode(geometry: armGeo)
        rightArm.position = SCNVector3(0.56, 1.44, -0.22)
        rightArm.eulerAngles = SCNVector3(1.15, 0, 0)
        rightArm.name = "REMOTE_\(id)_BODY"
        rootNode.addChildNode(rightArm)

        // Weapon model (reflects opponent's equipped weapon skin)
        let rifleRoot = SCNNode()
        rifleRoot.position = SCNVector3(0.46, 1.48, -0.45)

        let receiverGeo = SCNBox(width: 0.14, height: 0.18, length: 0.90, chamferRadius: 0.02)
        receiverGeo.materials = [weaponBodyMat]
        let receiver = SCNNode(geometry: receiverGeo)
        receiver.position = SCNVector3(0, 0, -0.16)
        rifleRoot.addChildNode(receiver)

        let railGeo = SCNBox(width: 0.16, height: 0.04, length: 0.72, chamferRadius: 0.01)
        railGeo.materials = [weaponAccentMat]
        let rail = SCNNode(geometry: railGeo)
        rail.position = SCNVector3(0, 0.09, -0.22)
        rifleRoot.addChildNode(rail)

        rifleMuzzleNode.position = SCNVector3(0, 0.02, -0.68)
        rifleRoot.addChildNode(rifleMuzzleNode)
        rootNode.addChildNode(rifleRoot)

        // Head & glowing visor facing -Z
        let headGeo = SCNBox(width: 0.48, height: 0.48, length: 0.48, chamferRadius: 0.07)
        headGeo.materials = [armorMat]
        let head = SCNNode(geometry: headGeo)
        head.position = SCNVector3(0, 2.24, 0)
        head.name = "REMOTE_\(id)_HEAD"
        rootNode.addChildNode(head)

        let visorGeo = SCNBox(width: 0.40, height: 0.14, length: 0.08, chamferRadius: 0.02)
        visorGeo.materials = [visorMat]
        let visor = SCNNode(geometry: visorGeo)
        visor.position = SCNVector3(0, 2.26, -0.23)
        visor.name = "REMOTE_\(id)_HEAD"
        rootNode.addChildNode(visor)

        // Floating Billboard: Name + Health Bar
        billboardNode.position = SCNVector3(0, 2.86, 0)
        let bb = SCNBillboardConstraint()
        bb.freeAxes = .Y
        billboardNode.constraints = [bb]

        let bgBarGeo = SCNBox(width: 1.24, height: 0.13, length: 0.02, chamferRadius: 0.02)
        let bgBarMat = SCNMaterial()
        bgBarMat.diffuse.contents = UIColor(white: 0.05, alpha: 0.85)
        bgBarMat.lightingModel = .constant
        bgBarGeo.materials = [bgBarMat]
        let bgBar = SCNNode(geometry: bgBarGeo)
        billboardNode.addChildNode(bgBar)

        let fillGeo = SCNBox(width: 1.18, height: 0.085, length: 0.03, chamferRadius: 0.01)
        let hMat = SCNMaterial()
        hMat.diffuse.contents = UIColor(hex: "#00E676")
        hMat.emission.contents = UIColor(hex: "#00E676")
        hMat.lightingModel = .constant
        fillGeo.materials = [hMat]
        self.hpMat = hMat

        let fillNode = SCNNode(geometry: fillGeo)
        fillNode.position = SCNVector3(0, 0, 0.01)
        self.hpBarFill = fillNode
        billboardNode.addChildNode(fillNode)

        let txt = SCNText(string: name, extrusionDepth: 0.02)
        txt.font = UIFont.boldSystemFont(ofSize: 0.34)
        txt.flatness = 0.2
        let tMat = SCNMaterial()
        tMat.diffuse.contents = UIColor.white
        tMat.emission.contents = UIColor(hex: "#00F0FF")
        tMat.lightingModel = .constant
        txt.materials = [tMat]
        self.nameTextGeo = txt

        let tNode = SCNNode(geometry: txt)
        tNode.position = SCNVector3(0, 0.16, 0)
        self.nameTextNode = tNode
        billboardNode.addChildNode(tNode)
        rootNode.addChildNode(billboardNode)

        centerNamePivot()
        applySkins(weaponSkinID: weaponSkinID, mechSkinID: mechSkinID)
    }

    private func centerNamePivot() {
        let (minV, maxV) = nameTextNode.boundingBox
        let width = maxV.x - minV.x
        nameTextNode.pivot = SCNMatrix4MakeTranslation(minV.x + width * 0.5, minV.y, 0)
    }

    func updateName(_ newName: String) {
        if newName != playerName {
            playerName = newName
            nameTextGeo.string = newName
            centerNamePivot()
        }
    }

    func applySkins(weaponSkinID: String, mechSkinID: String) {
        if mechSkinID != currentMechSkinID {
            currentMechSkinID = mechSkinID
            let mech = MechSkin.find(id: mechSkinID)
            armorMat.diffuse.contents = mech.armorColor
            armorMat.metalness.contents = 0.65
            armorMat.roughness.contents = 0.32

            trimMat.diffuse.contents = mech.trimColor
            trimMat.metalness.contents = 0.5
            trimMat.roughness.contents = 0.45

            coreMat.diffuse.contents = mech.coreGlowColor
            coreMat.emission.contents = mech.coreGlowColor
            coreMat.lightingModel = .constant

            visorMat.diffuse.contents = mech.visorColor
            visorMat.emission.contents = mech.visorColor
            visorMat.lightingModel = .constant
        }

        if weaponSkinID != currentWeaponSkinID {
            currentWeaponSkinID = weaponSkinID
            let ws = WeaponSkin.find(id: weaponSkinID)
            weaponBodyMat.diffuse.contents = ws.bodyColor
            weaponBodyMat.metalness.contents = 0.7
            weaponBodyMat.roughness.contents = 0.3

            weaponAccentMat.diffuse.contents = ws.accentColor
            weaponAccentMat.emission.contents = ws.accentColor
            weaponAccentMat.lightingModel = .constant
        }
    }

    func updateHealthBar(hp: Float, maxHp: Float) {
        self.hp = hp
        self.maxHp = max(1, maxHp)
        let ratio = max(0.001, min(1.0, hp / self.maxHp))
        hpBarFill.scale = SCNVector3(ratio, 1.0, 1.0)
        hpBarFill.position.x = -0.59 * (1.0 - ratio)

        let barColor: UIColor
        if ratio > 0.55 {
            barColor = UIColor(hex: "#00E676")
        } else if ratio > 0.28 {
            barColor = UIColor(hex: "#FFB800")
        } else {
            barColor = UIColor(hex: "#FF2A55")
        }
        hpMat.diffuse.contents = barColor
        hpMat.emission.contents = barColor
    }

    func update(dt: TimeInterval) {
        rootNode.isHidden = !alive
        guard alive else { return }

        let fdt = Float(dt)
        let pos = rootNode.position
        let dist = hypot(targetPosition.x - pos.x, targetPosition.z - pos.z)

        // Snap on large respawn teleports so remote player doesn't glide across arena
        if dist > 22.0 {
            rootNode.position = targetPosition
            rootNode.eulerAngles.y = targetYaw
        } else {
            let lerpFactor = min(1.0, fdt * 16.0)
            rootNode.position = SCNVector3(
                pos.x + (targetPosition.x - pos.x) * lerpFactor,
                pos.y + (targetPosition.y - pos.y) * lerpFactor,
                pos.z + (targetPosition.z - pos.z) * lerpFactor
            )
            rootNode.eulerAngles.y = shortestAngleLerp(current: rootNode.eulerAngles.y, target: targetYaw, t: lerpFactor)
        }

        // Smooth walk leg cycle animation
        if isMoving || dist > 0.08 {
            walkPhase += fdt * 10.5
            let swing = sin(walkPhase) * 0.45
            leftLegPivot.eulerAngles.x = swing
            rightLegPivot.eulerAngles.x = -swing
        } else {
            leftLegPivot.eulerAngles.x *= 0.85
            rightLegPivot.eulerAngles.x *= 0.85
        }
    }
}

/// Multi-part AI combat unit (supports standalone simulation and Co-op host replica syncing).
final class EnemyEntity {
    let id: String
    let isElite: Bool
    let rootNode = SCNNode()

    private let leftLegPivot = SCNNode()
    private let rightLegPivot = SCNNode()
    private let hpBarFill: SCNNode
    private let hpMat: SCNMaterial

    var hp: Float
    let maxHp: Float
    var speed: Float
    var shootCooldown: TimeInterval
    var attackTimer: TimeInterval
    var isDead: Bool = false

    // Target interpolation state for non-host Co-op replicas
    var replicaTargetPos: SCNVector3?
    var replicaTargetYaw: Float?
    private var walkPhase: Float = 0

    var muzzleWorldPosition: SCNVector3 {
        let p = rootNode.position
        return SCNVector3(p.x, p.y + (isElite ? 1.85 : 1.55), p.z)
    }

    init(id: String = UUID().uuidString, position: SCNVector3, isElite: Bool, wave: Int) {
        self.id = id
        self.isElite = isElite
        let scale: Float = isElite ? 1.24 : 1.0
        self.maxHp = isElite ? (160 + Float(wave) * 28) : (75 + Float(wave) * 14)
        self.hp = self.maxHp
        self.speed = isElite ? 4.3 : 5.4
        self.shootCooldown = isElite ? 1.15 : 1.65
        self.attackTimer = Double.random(in: 0.6...1.4)

        rootNode.position = position
        rootNode.scale = SCNVector3(scale, scale, scale)

        let bodyColor = isElite ? UIColor(hex: "#3A1432") : UIColor(hex: "#2B1E1F")
        let glowColor = isElite ? UIColor(hex: "#D946EF") : UIColor(hex: "#FF3B30")

        let armorMat = SCNMaterial()
        armorMat.diffuse.contents = bodyColor
        armorMat.metalness.contents = 0.68
        armorMat.roughness.contents = 0.35

        let darkMat = SCNMaterial()
        darkMat.diffuse.contents = UIColor(hex: "#141418")
        darkMat.metalness.contents = 0.55

        let glowMat = SCNMaterial()
        glowMat.diffuse.contents = glowColor
        glowMat.emission.contents = glowColor
        glowMat.lightingModel = .constant

        // Legs
        leftLegPivot.position = SCNVector3(-0.22, 0.90, 0)
        rightLegPivot.position = SCNVector3(0.22, 0.90, 0)
        rootNode.addChildNode(leftLegPivot)
        rootNode.addChildNode(rightLegPivot)

        let legGeo = SCNBox(width: 0.25, height: 0.90, length: 0.28, chamferRadius: 0.03)
        legGeo.materials = [darkMat]
        for pivot in [leftLegPivot, rightLegPivot] {
            let l = SCNNode(geometry: legGeo)
            l.position = SCNVector3(0, -0.45, 0)
            l.name = "ENEMY_\(id)_BODY"
            pivot.addChildNode(l)
        }

        // Torso
        let torsoGeo = SCNBox(width: 0.84, height: 0.96, length: 0.54, chamferRadius: 0.06)
        torsoGeo.materials = [armorMat]
        let torso = SCNNode(geometry: torsoGeo)
        torso.position = SCNVector3(0, 1.40, 0)
        torso.name = "ENEMY_\(id)_BODY"
        rootNode.addChildNode(torso)

        // Core
        let coreGeo = SCNBox(width: 0.32, height: 0.24, length: 0.08, chamferRadius: 0.02)
        coreGeo.materials = [glowMat]
        let core = SCNNode(geometry: coreGeo)
        core.position = SCNVector3(0, 1.48, -0.26)
        core.name = "ENEMY_\(id)_BODY"
        rootNode.addChildNode(core)

        // Head + Visor (faces -Z)
        let headGeo = SCNBox(width: 0.46, height: 0.46, length: 0.46, chamferRadius: 0.06)
        headGeo.materials = [armorMat]
        let head = SCNNode(geometry: headGeo)
        head.position = SCNVector3(0, 2.16, 0)
        head.name = "ENEMY_\(id)_HEAD"
        rootNode.addChildNode(head)

        let visorGeo = SCNBox(width: 0.38, height: 0.13, length: 0.08, chamferRadius: 0.02)
        visorGeo.materials = [glowMat]
        let visor = SCNNode(geometry: visorGeo)
        visor.position = SCNVector3(0, 2.18, -0.22)
        visor.name = "ENEMY_\(id)_HEAD"
        rootNode.addChildNode(visor)

        // Arms & Plasma Carbine
        let armGeo = SCNBox(width: 0.20, height: 0.60, length: 0.22, chamferRadius: 0.03)
        armGeo.materials = [darkMat]
        let gunArm = SCNNode(geometry: armGeo)
        gunArm.position = SCNVector3(0.52, 1.44, -0.25)
        gunArm.eulerAngles = SCNVector3(1.25, 0, 0)
        gunArm.name = "ENEMY_\(id)_BODY"
        rootNode.addChildNode(gunArm)

        let blasterGeo = SCNBox(width: 0.14, height: 0.16, length: 0.72, chamferRadius: 0.02)
        blasterGeo.materials = [darkMat]
        let blaster = SCNNode(geometry: blasterGeo)
        blaster.position = SCNVector3(0.46, 1.46, -0.62)
        blaster.name = "ENEMY_\(id)_BODY"
        rootNode.addChildNode(blaster)

        // Floating Health Bar
        let bbNode = SCNNode()
        bbNode.position = SCNVector3(0, 2.68, 0)
        let bb = SCNBillboardConstraint()
        bb.freeAxes = .Y
        bbNode.constraints = [bb]

        let bgGeo = SCNBox(width: 1.05, height: 0.11, length: 0.02, chamferRadius: 0.01)
        let bgMat = SCNMaterial()
        bgMat.diffuse.contents = UIColor(white: 0.05, alpha: 0.85)
        bgMat.lightingModel = .constant
        bgGeo.materials = [bgMat]
        bbNode.addChildNode(SCNNode(geometry: bgGeo))

        let fGeo = SCNBox(width: 1.0, height: 0.075, length: 0.03, chamferRadius: 0.01)
        let fMat = SCNMaterial()
        fMat.diffuse.contents = glowColor
        fMat.emission.contents = glowColor
        fMat.lightingModel = .constant
        fGeo.materials = [fMat]
        self.hpMat = fMat

        let fNode = SCNNode(geometry: fGeo)
        fNode.position = SCNVector3(0, 0, 0.01)
        self.hpBarFill = fNode
        bbNode.addChildNode(fNode)

        rootNode.addChildNode(bbNode)
    }

    func updateHealthVisual() {
        let ratio = max(0.001, min(1.0, hp / max(1, maxHp)))
        hpBarFill.scale = SCNVector3(ratio, 1.0, 1.0)
        hpBarFill.position.x = -0.50 * (1.0 - ratio)
    }

    func animateLegs(dt: TimeInterval, moving: Bool) {
        if moving {
            walkPhase += Float(dt) * 8.5
            let swing = sin(walkPhase) * 0.42
            leftLegPivot.eulerAngles.x = swing
            rightLegPivot.eulerAngles.x = -swing
        } else {
            leftLegPivot.eulerAngles.x *= 0.85
            rightLegPivot.eulerAngles.x *= 0.85
        }
    }

    func applyReplicaInterpolation(dt: TimeInterval) {
        guard let target = replicaTargetPos else { return }
        let fdt = Float(dt)
        let p = rootNode.position
        let dist = hypot(target.x - p.x, target.z - p.z)
        let alpha = min(1.0, fdt * 12.0)
        rootNode.position = SCNVector3(
            p.x + (target.x - p.x) * alpha,
            p.y + (target.y - p.y) * alpha,
            p.z + (target.z - p.z) * alpha
        )
        if let ty = replicaTargetYaw {
            rootNode.eulerAngles.y = shortestAngleLerp(current: rootNode.eulerAngles.y, target: ty, t: alpha)
        }
        animateLegs(dt: dt, moving: dist > 0.08)
    }
}
