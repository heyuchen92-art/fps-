import SwiftUI
import Combine
import UIKit

extension UIColor {
    convenience init(hex: String, alpha: CGFloat = 1.0) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        var rgbValue: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgbValue)
        let r = CGFloat((rgbValue & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((rgbValue & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(rgbValue & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

extension Color {
    init(hex: String, opacity: Double = 1.0) {
        self.init(uiColor: UIColor(hex: hex, alpha: CGFloat(opacity)))
    }
}

enum ControlMode: String, CaseIterable, Identifiable, Codable {
    case auto = "auto"
    case touch = "touch"
    case keyboardMouse = "keyboardMouse"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "自动检测"
        case .touch: return "强制触屏"
        case .keyboardMouse: return "纯键鼠"
        }
    }

    var shortHint: String {
        switch self {
        case .auto: return "无外接鼠标时自动开启触屏，连接鼠标后自动切换指针锁定"
        case .touch: return "始终显示虚拟摇杆与触屏按键，关闭鼠标指针锁定"
        case .keyboardMouse: return "隐藏虚拟按键，启用外接键鼠指针锁定操控"
        }
    }
}

enum GraphicsQuality: String, CaseIterable, Identifiable, Codable {
    case low = "low"
    case medium = "medium"
    case high = "high"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .low: return "流畅"
        case .medium: return "均衡"
        case .high: return "极致"
        }
    }
}

enum MultiplayerMode: String, CaseIterable, Identifiable, Codable {
    case pvp = "pvp"
    case coop = "coop"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pvp: return "PVP 决斗"
        case .coop: return "双人合作打 AI"
        }
    }

    var shortSubtitle: String {
        switch self {
        case .pvp: return "玩家实时对抗 · 3秒重生 · 击杀获金币"
        case .coop: return "联手抵御 AI 波次 · 共享击杀奖励"
        }
    }
}

struct WeaponSkin: Identifiable, Equatable {
    let id: String
    let name: String
    let price: Int
    let bodyHex: String
    let secondaryHex: String
    let accentHex: String
    let lensHex: String

    var bodyColor: UIColor { UIColor(hex: bodyHex) }
    var secondaryColor: UIColor { UIColor(hex: secondaryHex) }
    var accentColor: UIColor { UIColor(hex: accentHex) }
    var lensColor: UIColor { UIColor(hex: lensHex) }

    static let catalog: [WeaponSkin] = [
        WeaponSkin(
            id: "default_neon",
            name: "先锋青锋",
            price: 0,
            bodyHex: "#1E293B",
            secondaryHex: "#0F172A",
            accentHex: "#00F0FF",
            lensHex: "#00E5FF"
        ),
        WeaponSkin(
            id: "arctic_viper",
            name: "极地白蝰",
            price: 200,
            bodyHex: "#CBD5E1",
            secondaryHex: "#334155",
            accentHex: "#38BDF8",
            lensHex: "#7DD3FC"
        ),
        WeaponSkin(
            id: "crimson_overdrive",
            name: "绯红超频",
            price: 350,
            bodyHex: "#2B141A",
            secondaryHex: "#180B10",
            accentHex: "#FF2A55",
            lensHex: "#FF6B8A"
        ),
        WeaponSkin(
            id: "emerald_pulse",
            name: "翡翠脉冲",
            price: 450,
            bodyHex: "#122620",
            secondaryHex: "#0A1713",
            accentHex: "#00E676",
            lensHex: "#69F0AE"
        ),
        WeaponSkin(
            id: "golden_sovereign",
            name: "黄金主宰",
            price: 750,
            bodyHex: "#3B2F14",
            secondaryHex: "#1C160A",
            accentHex: "#FFB800",
            lensHex: "#FFE066"
        ),
        WeaponSkin(
            id: "void_phantom",
            name: "虚空幻影",
            price: 950,
            bodyHex: "#1B122C",
            secondaryHex: "#0E0918",
            accentHex: "#C026D3",
            lensHex: "#E879F9"
        )
    ]

    static func find(id: String) -> WeaponSkin {
        catalog.first(where: { $0.id == id }) ?? catalog[0]
    }
}

struct MechSkin: Identifiable, Equatable {
    let id: String
    let name: String
    let price: Int
    let armorHex: String
    let trimHex: String
    let coreGlowHex: String
    let visorHex: String

    var armorColor: UIColor { UIColor(hex: armorHex) }
    var trimColor: UIColor { UIColor(hex: trimHex) }
    var coreGlowColor: UIColor { UIColor(hex: coreGlowHex) }
    var visorColor: UIColor { UIColor(hex: visorHex) }

    static let catalog: [MechSkin] = [
        MechSkin(
            id: "default_cobalt",
            name: "蔚蓝机兵",
            price: 0,
            armorHex: "#243B55",
            trimHex: "#101E2E",
            coreGlowHex: "#00F0FF",
            visorHex: "#00FFFF"
        ),
        MechSkin(
            id: "obsidian_reaper",
            name: "黑曜死神",
            price: 280,
            armorHex: "#1A1A22",
            trimHex: "#0D0D12",
            coreGlowHex: "#FF2A55",
            visorHex: "#FF477E"
        ),
        MechSkin(
            id: "ghost_chrome",
            name: "银翼幽灵",
            price: 400,
            armorHex: "#94A3B8",
            trimHex: "#334155",
            coreGlowHex: "#38BDF8",
            visorHex: "#E0F2FE"
        ),
        MechSkin(
            id: "titan_emerald",
            name: "森境泰坦",
            price: 520,
            armorHex: "#1E3A2F",
            trimHex: "#102019",
            coreGlowHex: "#00E676",
            visorHex: "#69F0AE"
        ),
        MechSkin(
            id: "solar_valkyrie",
            name: "炽日女武神",
            price: 800,
            armorHex: "#4A3214",
            trimHex: "#221608",
            coreGlowHex: "#FFB800",
            visorHex: "#FFE066"
        ),
        MechSkin(
            id: "inferno_violet",
            name: "星云霸主",
            price: 1000,
            armorHex: "#2E1A47",
            trimHex: "#160C24",
            coreGlowHex: "#D946EF",
            visorHex: "#F0ABFC"
        )
    ]

    static func find(id: String) -> MechSkin {
        catalog.first(where: { $0.id == id }) ?? catalog[0]
    }
}

struct WeaponAttachment: Identifiable, Equatable {
    let id: String
    let name: String
    let detail: String
    let price: Int
    let statBadge: String

    static let holoSightID = "holo_sight"
    static let rapidRailID = "rapid_rail"
    static let stabilizerID = "stabilizer"
    static let extMagID = "ext_mag"

    static let catalog: [WeaponAttachment] = [
        WeaponAttachment(
            id: holoSightID,
            name: "全息瞄具",
            detail: "开镜放大更清晰，降低移动散射",
            price: 180,
            statBadge: "精准 +20%"
        ),
        WeaponAttachment(
            id: rapidRailID,
            name: "磁轨加速器",
            detail: "提升连射射速，缩短射击间隔",
            price: 260,
            statBadge: "射速 +22%"
        ),
        WeaponAttachment(
            id: stabilizerID,
            name: "枪口补偿器",
            detail: "大幅降低垂直后坐力与枪口抖动",
            price: 220,
            statBadge: "稳定 +35%"
        ),
        WeaponAttachment(
            id: extMagID,
            name: "高能扩容弹匣",
            detail: "基础弹匣从 30 发扩容至 45 发",
            price: 300,
            statBadge: "弹容 +15"
        )
    ]
}

struct AttachmentSnapshot: Equatable {
    let hasHoloSight: Bool
    let hasRapidRail: Bool
    let hasStabilizer: Bool
    let hasExtMag: Bool

    var fireInterval: TimeInterval { hasRapidRail ? 0.088 : 0.115 }
    var recoilFactor: Float { hasStabilizer ? 0.62 : 1.0 }
    var magazineCapacity: Int { hasExtMag ? 45 : 30 }
    var adsFOVDelta: Double { hasHoloSight ? 18.0 : 12.0 }
}

final class GameSettings: ObservableObject {
    @Published var playerName: String = "VANGUARD-01" {
        didSet { scheduleSave() }
    }
    @Published var controlMode: ControlMode = .auto {
        didSet { scheduleSave() }
    }
    @Published var mouseSensitivity: Double = 1.0 {
        didSet { scheduleSave() }
    }
    @Published var touchSensitivity: Double = 1.0 {
        didSet { scheduleSave() }
    }
    @Published var fieldOfView: Double = 78.0 {
        didSet { scheduleSave() }
    }
    @Published var graphicsQuality: GraphicsQuality = .high {
        didSet { scheduleSave() }
    }
    @Published var soundEnabled: Bool = true {
        didSet { scheduleSave() }
    }
    @Published var soundVolume: Double = 0.85 {
        didSet { scheduleSave() }
    }

    @Published var coins: Int = 350 {
        didSet { scheduleSave() }
    }
    @Published var ownedWeaponSkins: Set<String> = ["default_neon"] {
        didSet { scheduleSave() }
    }
    @Published var equippedWeaponSkinID: String = "default_neon" {
        didSet { scheduleSave() }
    }
    @Published var ownedMechSkins: Set<String> = ["default_cobalt"] {
        didSet { scheduleSave() }
    }
    @Published var equippedMechSkinID: String = "default_cobalt" {
        didSet { scheduleSave() }
    }
    @Published var ownedAttachments: Set<String> = [] {
        didSet { scheduleSave() }
    }
    @Published var equippedAttachments: Set<String> = [] {
        didSet { scheduleSave() }
    }

    @Published var highScore: Int = 0 {
        didSet { scheduleSave() }
    }
    @Published var totalKills: Int = 0 {
        didSet { scheduleSave() }
    }
    @Published var totalWins: Int = 0 {
        didSet { scheduleSave() }
    }
    @Published var playerXP: Int = 0 {
        didSet { scheduleSave() }
    }
    @Published var lastRoomCode: String = "88421" {
        didSet { scheduleSave() }
    }

    private var suppressSave = false

    var currentWeaponSkin: WeaponSkin {
        WeaponSkin.find(id: equippedWeaponSkinID)
    }

    var currentMechSkin: MechSkin {
        MechSkin.find(id: equippedMechSkinID)
    }

    var playerLevel: Int {
        max(1, 1 + (playerXP / 300))
    }

    var levelProgress: Double {
        Double(playerXP % 300) / 300.0
    }

    var attachmentSnapshot: AttachmentSnapshot {
        AttachmentSnapshot(
            hasHoloSight: equippedAttachments.contains(WeaponAttachment.holoSightID),
            hasRapidRail: equippedAttachments.contains(WeaponAttachment.rapidRailID),
            hasStabilizer: equippedAttachments.contains(WeaponAttachment.stabilizerID),
            hasExtMag: equippedAttachments.contains(WeaponAttachment.extMagID)
        )
    }

    init() {
        loadFromDisk()
    }

    func shouldUseTouchControls(hasExternalMouse: Bool) -> Bool {
        switch controlMode {
        case .auto:
            return !hasExternalMouse
        case .touch:
            return true
        case .keyboardMouse:
            return false
        }
    }

    func sanitizedPlayerName() -> String {
        let trimmed = playerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "VANGUARD-01" }
        return String(trimmed.prefix(14))
    }

    func loadFromDisk() {
        suppressSave = true
        defer { suppressSave = false }
        guard let data = SaveManager.shared.load() else { return }
        playerName = data.playerName
        controlMode = ControlMode(rawValue: data.controlModeRawValue) ?? .auto
        mouseSensitivity = data.mouseSensitivity
        touchSensitivity = data.touchSensitivity
        fieldOfView = data.fieldOfView
        graphicsQuality = GraphicsQuality(rawValue: data.graphicsQualityRawValue) ?? .high
        soundEnabled = data.soundEnabled
        soundVolume = data.soundVolume
        coins = data.coins
        ownedWeaponSkins = Set(data.ownedWeaponSkins).union(["default_neon"])
        equippedWeaponSkinID = ownedWeaponSkins.contains(data.equippedWeaponSkinID) ? data.equippedWeaponSkinID : "default_neon"
        ownedMechSkins = Set(data.ownedMechSkins).union(["default_cobalt"])
        equippedMechSkinID = ownedMechSkins.contains(data.equippedMechSkinID) ? data.equippedMechSkinID : "default_cobalt"
        ownedAttachments = Set(data.ownedAttachments)
        equippedAttachments = Set(data.equippedAttachments).intersection(ownedAttachments)
        highScore = data.highScore
        totalKills = data.totalKills
        totalWins = data.totalWins
        playerXP = data.playerXP
        if data.lastRoomCode.count >= 4 && data.lastRoomCode.count <= 6 {
            lastRoomCode = data.lastRoomCode
        }
    }

    func saveNow() {
        guard !suppressSave else { return }
        SaveManager.shared.save(settings: self)
    }

    private func scheduleSave() {
        guard !suppressSave else { return }
        SaveManager.shared.save(settings: self)
    }

    @discardableResult
    func buyOrEquipWeaponSkin(_ skin: WeaponSkin) -> (success: Bool, message: String) {
        if ownedWeaponSkins.contains(skin.id) {
            equippedWeaponSkinID = skin.id
            saveNow()
            return (true, "已装备武器皮肤：\(skin.name)")
        }
        guard coins >= skin.price else {
            return (false, "金币不足，需要 \(skin.price) 金币")
        }
        coins -= skin.price
        ownedWeaponSkins.insert(skin.id)
        equippedWeaponSkinID = skin.id
        saveNow()
        return (true, "已购买并装备：\(skin.name)")
    }

    @discardableResult
    func buyOrEquipMechSkin(_ skin: MechSkin) -> (success: Bool, message: String) {
        if ownedMechSkins.contains(skin.id) {
            equippedMechSkinID = skin.id
            saveNow()
            return (true, "已装备机甲皮肤：\(skin.name)")
        }
        guard coins >= skin.price else {
            return (false, "金币不足，需要 \(skin.price) 金币")
        }
        coins -= skin.price
        ownedMechSkins.insert(skin.id)
        equippedMechSkinID = skin.id
        saveNow()
        return (true, "已购买并装备：\(skin.name)")
    }

    @discardableResult
    func buyOrToggleAttachment(_ att: WeaponAttachment) -> (success: Bool, message: String) {
        if ownedAttachments.contains(att.id) {
            if equippedAttachments.contains(att.id) {
                equippedAttachments.remove(att.id)
                saveNow()
                return (true, "已卸下配件：\(att.name)")
            } else {
                equippedAttachments.insert(att.id)
                saveNow()
                return (true, "已装配配件：\(att.name)")
            }
        }
        guard coins >= att.price else {
            return (false, "金币不足，需要 \(att.price) 金币")
        }
        coins -= att.price
        ownedAttachments.insert(att.id)
        equippedAttachments.insert(att.id)
        saveNow()
        return (true, "已购买并装配：\(att.name)")
    }

    func addReward(coins deltaCoins: Int, xp deltaXP: Int, kills deltaKills: Int = 0, win: Bool = false) {
        coins += max(0, deltaCoins)
        playerXP += max(0, deltaXP)
        totalKills += max(0, deltaKills)
        if win { totalWins += 1 }
        saveNow()
    }

    func recordHighScore(_ score: Int) {
        if score > highScore {
            highScore = score
            saveNow()
        }
    }

    func resetAllData() {
        suppressSave = true
        playerName = "VANGUARD-01"
        controlMode = .auto
        mouseSensitivity = 1.0
        touchSensitivity = 1.0
        fieldOfView = 78.0
        graphicsQuality = .high
        soundEnabled = true
        soundVolume = 0.85
        coins = 350
        ownedWeaponSkins = ["default_neon"]
        equippedWeaponSkinID = "default_neon"
        ownedMechSkins = ["default_cobalt"]
        equippedMechSkinID = "default_cobalt"
        ownedAttachments = []
        equippedAttachments = []
        highScore = 0
        totalKills = 0
        totalWins = 0
        playerXP = 0
        lastRoomCode = "88421"
        suppressSave = false
        SaveManager.shared.reset()
        saveNow()
    }
}
