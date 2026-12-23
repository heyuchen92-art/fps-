import Foundation

struct CyberFrontierSaveData: Codable {
    var playerName: String
    var controlModeRawValue: String
    var mouseSensitivity: Double
    var touchSensitivity: Double
    var fieldOfView: Double
    var graphicsQualityRawValue: String
    var soundEnabled: Bool
    var soundVolume: Double
    var coins: Int
    var ownedWeaponSkins: [String]
    var equippedWeaponSkinID: String
    var ownedMechSkins: [String]
    var equippedMechSkinID: String
    var ownedAttachments: [String]
    var equippedAttachments: [String]
    var highScore: Int
    var totalKills: Int
    var totalWins: Int
    var playerXP: Int
    var lastRoomCode: String

    enum CodingKeys: String, CodingKey {
        case playerName
        case controlModeRawValue
        case mouseSensitivity
        case touchSensitivity
        case fieldOfView
        case graphicsQualityRawValue
        case soundEnabled
        case soundVolume
        case coins
        case ownedWeaponSkins
        case equippedWeaponSkinID
        case ownedMechSkins
        case equippedMechSkinID
        case ownedAttachments
        case equippedAttachments
        case highScore
        case totalKills
        case totalWins
        case playerXP
        case lastRoomCode
    }

    init(
        playerName: String,
        controlModeRawValue: String,
        mouseSensitivity: Double,
        touchSensitivity: Double,
        fieldOfView: Double,
        graphicsQualityRawValue: String,
        soundEnabled: Bool,
        soundVolume: Double,
        coins: Int,
        ownedWeaponSkins: [String],
        equippedWeaponSkinID: String,
        ownedMechSkins: [String],
        equippedMechSkinID: String,
        ownedAttachments: [String],
        equippedAttachments: [String],
        highScore: Int,
        totalKills: Int,
        totalWins: Int,
        playerXP: Int,
        lastRoomCode: String
    ) {
        self.playerName = playerName
        self.controlModeRawValue = controlModeRawValue
        self.mouseSensitivity = mouseSensitivity
        self.touchSensitivity = touchSensitivity
        self.fieldOfView = fieldOfView
        self.graphicsQualityRawValue = graphicsQualityRawValue
        self.soundEnabled = soundEnabled
        self.soundVolume = soundVolume
        self.coins = coins
        self.ownedWeaponSkins = ownedWeaponSkins
        self.equippedWeaponSkinID = equippedWeaponSkinID
        self.ownedMechSkins = ownedMechSkins
        self.equippedMechSkinID = equippedMechSkinID
        self.ownedAttachments = ownedAttachments
        self.equippedAttachments = equippedAttachments
        self.highScore = highScore
        self.totalKills = totalKills
        self.totalWins = totalWins
        self.playerXP = playerXP
        self.lastRoomCode = lastRoomCode
    }

    // Backwards-compatible decoding so older saves keep skins/coins/names
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playerName = try c.decodeIfPresent(String.self, forKey: .playerName) ?? "VANGUARD-01"
        controlModeRawValue = try c.decodeIfPresent(String.self, forKey: .controlModeRawValue) ?? ControlMode.auto.rawValue
        mouseSensitivity = try c.decodeIfPresent(Double.self, forKey: .mouseSensitivity) ?? 1.0
        touchSensitivity = try c.decodeIfPresent(Double.self, forKey: .touchSensitivity) ?? 1.0
        fieldOfView = try c.decodeIfPresent(Double.self, forKey: .fieldOfView) ?? 78.0
        graphicsQualityRawValue = try c.decodeIfPresent(String.self, forKey: .graphicsQualityRawValue) ?? GraphicsQuality.high.rawValue
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        soundVolume = try c.decodeIfPresent(Double.self, forKey: .soundVolume) ?? 0.85
        coins = try c.decodeIfPresent(Int.self, forKey: .coins) ?? 350
        ownedWeaponSkins = try c.decodeIfPresent([String].self, forKey: .ownedWeaponSkins) ?? ["default_neon"]
        equippedWeaponSkinID = try c.decodeIfPresent(String.self, forKey: .equippedWeaponSkinID) ?? "default_neon"
        ownedMechSkins = try c.decodeIfPresent([String].self, forKey: .ownedMechSkins) ?? ["default_cobalt"]
        equippedMechSkinID = try c.decodeIfPresent(String.self, forKey: .equippedMechSkinID) ?? "default_cobalt"
        ownedAttachments = try c.decodeIfPresent([String].self, forKey: .ownedAttachments) ?? []
        equippedAttachments = try c.decodeIfPresent([String].self, forKey: .equippedAttachments) ?? []
        highScore = try c.decodeIfPresent(Int.self, forKey: .highScore) ?? 0
        totalKills = try c.decodeIfPresent(Int.self, forKey: .totalKills) ?? 0
        totalWins = try c.decodeIfPresent(Int.self, forKey: .totalWins) ?? 0
        playerXP = try c.decodeIfPresent(Int.self, forKey: .playerXP) ?? 0
        lastRoomCode = try c.decodeIfPresent(String.self, forKey: .lastRoomCode) ?? "88421"
    }
}

final class SaveManager {
    static let shared = SaveManager()
    private let storageKey = "com.cyberfrontier.save.v3"
    private let legacyKey = "com.cyberfrontier.save.v2"
    private let queue = DispatchQueue(label: "com.cyberfrontier.saveQueue", qos: .utility)

    private init() {}

    func save(settings: GameSettings) {
        let payload = CyberFrontierSaveData(
            playerName: settings.playerName,
            controlModeRawValue: settings.controlMode.rawValue,
            mouseSensitivity: settings.mouseSensitivity,
            touchSensitivity: settings.touchSensitivity,
            fieldOfView: settings.fieldOfView,
            graphicsQualityRawValue: settings.graphicsQuality.rawValue,
            soundEnabled: settings.soundEnabled,
            soundVolume: settings.soundVolume,
            coins: settings.coins,
            ownedWeaponSkins: Array(settings.ownedWeaponSkins),
            equippedWeaponSkinID: settings.equippedWeaponSkinID,
            ownedMechSkins: Array(settings.ownedMechSkins),
            equippedMechSkinID: settings.equippedMechSkinID,
            ownedAttachments: Array(settings.ownedAttachments),
            equippedAttachments: Array(settings.equippedAttachments),
            highScore: settings.highScore,
            totalKills: settings.totalKills,
            totalWins: settings.totalWins,
            playerXP: settings.playerXP,
            lastRoomCode: settings.lastRoomCode
        )

        queue.async { [storageKey] in
            if let encoded = try? JSONEncoder().encode(payload) {
                UserDefaults.standard.set(encoded, forKey: storageKey)
            }
        }
    }

    func load() -> CyberFrontierSaveData? {
        let defaults = UserDefaults.standard
        let raw = defaults.data(forKey: storageKey) ?? defaults.data(forKey: legacyKey)
        guard let data = raw else { return nil }
        return try? JSONDecoder().decode(CyberFrontierSaveData.self, from: data)
    }

    func reset() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: legacyKey)
    }
}
