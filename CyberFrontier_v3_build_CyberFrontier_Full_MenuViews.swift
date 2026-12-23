import SwiftUI
import UIKit

// MARK: - Main Menu

struct MainMenuView: View {
    @ObservedObject var settings: GameSettings
    let hasExternalMouse: Bool
    let onStartSinglePlayer: () -> Void
    let onOpenMultiplayer: () -> Void
    let onOpenArmory: () -> Void
    let onOpenSettings: () -> Void

    @State private var editingName = false
    @State private var tempName = ""

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#050A16", opacity: 0.72), Color(hex: "#0B162C", opacity: 0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 26) {
                // Top Player Bar
                HStack {
                    Button {
                        tempName = settings.playerName
                        editingName = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 22))
                                .foregroundColor(Color(hex: "#00F0FF"))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(settings.sanitizedPlayerName())
                                        .font(.custom("Menlo-Bold", size: 14))
                                        .foregroundColor(.white)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 11))
                                        .foregroundColor(Color(hex: "#00F0FF"))
                                }
                                Text("LV.\(settings.playerLevel) · 最高分 \(settings.highScore)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "#00F0FF").opacity(0.45), lineWidth: 1))
                    }

                    Spacer()

                    HStack(spacing: 12) {
                        // Control Mode status pill
                        HStack(spacing: 6) {
                            Image(systemName: settings.shouldUseTouchControls(hasExternalMouse: hasExternalMouse) ? "hand.tap.fill" : "computermouse.fill")
                                .foregroundColor(Color(hex: "#00E676"))
                            Text(settings.controlMode.displayName)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.4))
                        .cornerRadius(10)

                        // Coin balance pill
                        HStack(spacing: 6) {
                            Image(systemName: "circle.hexagongrid.fill")
                                .foregroundColor(Color(hex: "#FFB800"))
                            Text("\(settings.coins)")
                                .font(.custom("Menlo-Bold", size: 15))
                                .foregroundColor(Color(hex: "#FFB800"))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.45))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "#FFB800").opacity(0.6), lineWidth: 1))
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 20)

                Spacer()

                // Title
                VStack(spacing: 8) {
                    Text("CYBER FRONTIER")
                        .font(.custom("Futura-Bold", size: 46))
                        .tracking(5)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(hex: "#00F0FF"), .white, Color(hex: "#FF2A85")],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .shadow(color: Color(hex: "#00F0FF").opacity(0.55), radius: 18)

                    Text("战术机甲竞技场 · 触屏 / 键鼠双模 · 实时房间联机")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.72))
                        .tracking(1.6)
                }

                // Menu Buttons
                VStack(spacing: 14) {
                    CyberMenuButton(
                        title: "单人战役",
                        subtitle: "SINGLE PLAYER · 波次 AI 生存",
                        icon: "flame.fill",
                        accent: Color(hex: "#00F0FF"),
                        action: onStartSinglePlayer
                    )

                    CyberMenuButton(
                        title: "多人联机",
                        subtitle: "MULTIPLAYER · 实时房间匹配 / PVP / 合作",
                        icon: "antenna.radiowaves.left.and.right",
                        accent: Color(hex: "#FF2A85"),
                        action: onOpenMultiplayer
                    )

                    HStack(spacing: 14) {
                        CyberCompactButton(title: "军械库与皮肤", icon: "shield.lefthalf.filled", accent: Color(hex: "#FFB800"), action: onOpenArmory)
                        CyberCompactButton(title: "系统设置", icon: "gearshape.fill", accent: Color(hex: "#00E676"), action: onOpenSettings)
                    }
                    .frame(maxWidth: 420)
                }

                Spacer()

                Text("当前装备：武器【\(settings.currentWeaponSkin.name)】 · 机甲【\(settings.currentMechSkin.name)】")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.bottom, 18)
            }
        }
        .alert("修改指挥官代号", isPresented: $editingName) {
            TextField("请输入名字 (最多14字符)", text: $tempName)
            Button("取消", role: .cancel) {}
            Button("保存") {
                let cleaned = tempName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty {
                    settings.playerName = String(cleaned.prefix(14))
                    settings.saveNow()
                }
            }
        }
    }
}

private struct CyberMenuButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button {
            SoundManager.shared.playUIClick()
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(accent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.custom("Menlo-Bold", size: 10))
                        .foregroundColor(accent.opacity(0.9))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(accent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: 420)
            .background(Color(hex: "#0C182E", opacity: 0.85))
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.75), lineWidth: 1.6))
            .shadow(color: accent.opacity(0.22), radius: 10)
        }
    }
}

private struct CyberCompactButton: View {
    let title: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button {
            SoundManager.shared.playUIClick()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundColor(accent)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(hex: "#0C182E", opacity: 0.85))
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.65), lineWidth: 1.4))
        }
    }
}

// MARK: - Multiplayer Lobby

struct MultiplayerLobbyView: View {
    @ObservedObject var settings: GameSettings
    let onClose: () -> Void
    let onJoinRoom: (String, MultiplayerMode) -> Void

    @State private var roomCode: String = ""
    @State private var selectedMode: MultiplayerMode = .pvp
    @State private var copiedHint = false

    private var isRoomValid: Bool {
        roomCode.count >= 4 && roomCode.count <= 6
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()

            VStack(spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("多人联机大厅")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundColor(.white)
                        Text("输入 4~6 位数字房间号匹配好友，零配置实时连接")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.65))
                    }
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }

                // Current load-out summary
                HStack(spacing: 12) {
                    LoadoutChip(
                        label: "指挥官",
                        value: settings.sanitizedPlayerName(),
                        color: Color(hex: "#00F0FF")
                    )
                    LoadoutChip(
                        label: "武器皮肤",
                        value: settings.currentWeaponSkin.name,
                        color: Color(hex: settings.currentWeaponSkin.accentHex)
                    )
                    LoadoutChip(
                        label: "机甲皮肤",
                        value: settings.currentMechSkin.name,
                        color: Color(hex: settings.currentMechSkin.coreGlowHex)
                    )
                }

                // Room code input & random generator
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("房间号（4~6 位数字）")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                        if copiedHint {
                            Text("已复制房间号！")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: "#00E676"))
                        }
                    }

                    HStack(spacing: 10) {
                        TextField("例如：88421", text: $roomCode)
                            .keyboardType(.numberPad)
                            .font(.custom("Menlo-Bold", size: 22))
                            .foregroundColor(Color(hex: "#00F0FF"))
                            .multilineTextAlignment(.center)
                            .padding(.vertical, 11)
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isRoomValid ? Color(hex: "#00F0FF") : Color(hex: "#FF2A55").opacity(0.7), lineWidth: 1.5)
                            )
                            .onChange(of: roomCode) { newValue in
                                let filtered = String(newValue.filter { $0.isNumber }.prefix(6))
                                if filtered != newValue { roomCode = filtered }
                            }

                        Button {
                            SoundManager.shared.playUIClick()
                            roomCode = NetworkManager.generateRandomRoomCode(length: 5)
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: "dice.fill")
                                Text("随机生成")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(width: 78, height: 50)
                            .background(Color(hex: "#FF2A85").opacity(0.32))
                            .cornerRadius(12)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "#FF2A85"), lineWidth: 1.2))
                        }

                        Button {
                            UIPasteboard.general.string = roomCode
                            copiedHint = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                copiedHint = false
                            }
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: "doc.on.doc")
                                Text("复制")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .frame(width: 58, height: 50)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(12)
                        }
                        .disabled(!isRoomValid)
                    }
                }

                // Mode selection cards
                HStack(spacing: 12) {
                    ForEach(MultiplayerMode.allCases) { mode in
                        let selected = (selectedMode == mode)
                        let accent = mode == .pvp ? Color(hex: "#FF2A85") : Color(hex: "#00E676")
                        Button {
                            SoundManager.shared.playUIClick()
                            selectedMode = mode
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: mode == .pvp ? "bolt.shield.fill" : "person.2.fill")
                                        .foregroundColor(accent)
                                    Text(mode.displayName)
                                        .font(.system(size: 15, weight: .heavy))
                                        .foregroundColor(.white)
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(accent)
                                    }
                                }
                                Text(mode.shortSubtitle)
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.7))
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(selected ? accent.opacity(0.18) : Color.black.opacity(0.35))
                            .cornerRadius(12)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? accent : Color.white.opacity(0.2), lineWidth: selected ? 2 : 1))
                        }
                    }
                }

                Button {
                    SoundManager.shared.playUIClick()
                    onJoinRoom(roomCode, selectedMode)
                } label: {
                    HStack {
                        Image(systemName: "play.fill")
                        Text(isRoomValid ? "进入战局（房间 \(roomCode)）" : "请输入 4~6 位数字房间号")
                            .font(.system(size: 16, weight: .heavy))
                    }
                    .foregroundColor(isRoomValid ? Color(hex: "#050A16") : .white.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(isRoomValid ? Color(hex: "#00F0FF") : Color.white.opacity(0.12))
                    .cornerRadius(14)
                }
                .disabled(!isRoomValid)
            }
            .padding(24)
            .frame(maxWidth: 580)
            .background(Color(hex: "#0A1426", opacity: 0.96))
            .cornerRadius(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: "#00F0FF").opacity(0.55), lineWidth: 1.5))
            .padding(20)
        }
        .onAppear {
            if roomCode.isEmpty {
                roomCode = settings.lastRoomCode
            }
        }
    }
}

private struct LoadoutChip: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.55))
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(value)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.35))
        .cornerRadius(10)
    }
}

// MARK: - Armory View (Skins & Attachments)

struct ArmoryView: View {
    @ObservedObject var settings: GameSettings
    let onClose: () -> Void
    let onAppearanceChanged: () -> Void

    @State private var tab: Int = 0
    @State private var feedbackText: String? = nil
    @State private var feedbackSuccess: Bool = true

    var body: some View {
        ZStack {
            Color.black.opacity(0.76).ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Text("军械库与皮肤系统")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: "circle.hexagongrid.fill")
                            .foregroundColor(Color(hex: "#FFB800"))
                        Text("\(settings.coins)")
                            .font(.custom("Menlo-Bold", size: 16))
                            .foregroundColor(Color(hex: "#FFB800"))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.45))
                    .cornerRadius(10)

                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }

                Picker("", selection: $tab) {
                    Text("武器皮肤").tag(0)
                    Text("机甲皮肤").tag(1)
                    Text("战术配件").tag(2)
                }
                .pickerStyle(.segmented)

                if let msg = feedbackText {
                    Text(msg)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(feedbackSuccess ? Color(hex: "#00E676") : Color(hex: "#FF2A55"))
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        if tab == 0 {
                            ForEach(WeaponSkin.catalog) { skin in
                                let owned = settings.ownedWeaponSkins.contains(skin.id)
                                let equipped = settings.equippedWeaponSkinID == skin.id
                                SkinCard(
                                    title: skin.name,
                                    primaryColor: Color(hex: skin.bodyHex),
                                    accentColor: Color(hex: skin.accentHex),
                                    price: skin.price,
                                    owned: owned,
                                    equipped: equipped
                                ) {
                                    let res = settings.buyOrEquipWeaponSkin(skin)
                                    handleResult(res)
                                }
                            }
                        } else if tab == 1 {
                            ForEach(MechSkin.catalog) { skin in
                                let owned = settings.ownedMechSkins.contains(skin.id)
                                let equipped = settings.equippedMechSkinID == skin.id
                                SkinCard(
                                    title: skin.name,
                                    primaryColor: Color(hex: skin.armorHex),
                                    accentColor: Color(hex: skin.coreGlowHex),
                                    price: skin.price,
                                    owned: owned,
                                    equipped: equipped
                                ) {
                                    let res = settings.buyOrEquipMechSkin(skin)
                                    handleResult(res)
                                }
                            }
                        } else {
                            ForEach(WeaponAttachment.catalog) { att in
                                let owned = settings.ownedAttachments.contains(att.id)
                                let equipped = settings.equippedAttachments.contains(att.id)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(att.name)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(.white)
                                        Spacer()
                                        Text(att.statBadge)
                                            .font(.custom("Menlo-Bold", size: 10))
                                            .foregroundColor(Color(hex: "#00F0FF"))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .background(Color(hex: "#00F0FF").opacity(0.15))
                                            .cornerRadius(6)
                                    }
                                    Text(att.detail)
                                        .font(.system(size: 11))
                                        .foregroundColor(.white.opacity(0.65))
                                    Button {
                                        let res = settings.buyOrToggleAttachment(att)
                                        handleResult(res)
                                    } label: {
                                        Text(equipped ? "已装配（点击卸下）" : (owned ? "装配" : "购买 · \(att.price) 金币"))
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(equipped ? Color(hex: "#050A16") : .white)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(equipped ? Color(hex: "#00E676") : (owned ? Color(hex: "#00F0FF").opacity(0.35) : Color(hex: "#FFB800").opacity(0.35)))
                                            .cornerRadius(8)
                                    }
                                }
                                .padding(12)
                                .background(Color.black.opacity(0.38))
                                .cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(equipped ? Color(hex: "#00E676") : Color.white.opacity(0.18), lineWidth: 1.4))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(22)
            .frame(maxWidth: 660, maxHeight: 540)
            .background(Color(hex: "#0A1426", opacity: 0.96))
            .cornerRadius(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: "#FFB800").opacity(0.55), lineWidth: 1.5))
            .padding(20)
        }
    }

    private func handleResult(_ res: (success: Bool, message: String)) {
        feedbackSuccess = res.success
        feedbackText = res.message
        if res.success {
            SoundManager.shared.playPurchase()
            onAppearanceChanged()
        } else {
            SoundManager.shared.playUIClick()
        }
    }
}

private struct SkinCard: View {
    let title: String
    let primaryColor: Color
    let accentColor: Color
    let price: Int
    let owned: Bool
    let equipped: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        LinearGradient(colors: [primaryColor, accentColor], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 48, height: 34)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(accentColor, lineWidth: 1.4))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                    Text(owned ? (equipped ? "当前已装备" : "已拥有") : "\(price) 金币")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(equipped ? Color(hex: "#00E676") : (owned ? .white.opacity(0.65) : Color(hex: "#FFB800")))
                }
                Spacer()
            }

            Button(action: action) {
                Text(equipped ? "已装备" : (owned ? "装备" : "购买并装备"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(equipped ? Color(hex: "#050A16") : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(equipped ? Color(hex: "#00E676") : (owned ? Color(hex: "#00F0FF").opacity(0.32) : Color(hex: "#FFB800").opacity(0.35)))
                    .cornerRadius(8)
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.38))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(equipped ? Color(hex: "#00E676") : Color.white.opacity(0.18), lineWidth: 1.4))
    }
}

// MARK: - Settings Panel

struct SettingsPanelView: View {
    @ObservedObject var settings: GameSettings
    let hasExternalMouse: Bool
    let onClose: () -> Void
    let onSettingsApplied: () -> Void

    @State private var showResetConfirm = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()

            VStack(spacing: 14) {
                HStack {
                    Text("系统设置")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        onSettingsApplied()
                        onClose()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Control mode switcher
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("操控模式")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                Text(hasExternalMouse ? "已检测到外接鼠标" : "未检测到外接鼠标")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(hasExternalMouse ? Color(hex: "#00E676") : Color(hex: "#FFB800"))
                            }

                            Picker("操控模式", selection: $settings.controlMode) {
                                ForEach(ControlMode.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: settings.controlMode) { _ in
                                onSettingsApplied()
                            }

                            Text(settings.controlMode.shortHint)
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .padding(12)
                        .background(Color.black.opacity(0.32))
                        .cornerRadius(12)

                        // Player Name
                        VStack(alignment: .leading, spacing: 6) {
                            Text("玩家自定义名字")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            TextField("输入名字", text: $settings.playerName)
                                .font(.custom("Menlo-Bold", size: 14))
                                .foregroundColor(Color(hex: "#00F0FF"))
                                .padding(10)
                                .background(Color.black.opacity(0.45))
                                .cornerRadius(10)
                                .onChange(of: settings.playerName) { v in
                                    if v.count > 14 { settings.playerName = String(v.prefix(14)) }
                                    onSettingsApplied()
                                }
                        }

                        SliderRow(title: "鼠标灵敏度", value: $settings.mouseSensitivity, range: 0.3...2.5, fmt: "%.2f")
                            .onChange(of: settings.mouseSensitivity) { _ in onSettingsApplied() }
                        SliderRow(title: "触屏视角灵敏度", value: $settings.touchSensitivity, range: 0.3...2.5, fmt: "%.2f")
                            .onChange(of: settings.touchSensitivity) { _ in onSettingsApplied() }
                        SliderRow(title: "视野范围 (FOV)", value: $settings.fieldOfView, range: 60...105, fmt: "%.0f°")
                            .onChange(of: settings.fieldOfView) { _ in onSettingsApplied() }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("画面品质")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                            Picker("画面品质", selection: $settings.graphicsQuality) {
                                ForEach(GraphicsQuality.allCases) { q in
                                    Text(q.displayName).tag(q)
                                }
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: settings.graphicsQuality) { _ in onSettingsApplied() }
                        }

                        Toggle(isOn: $settings.soundEnabled) {
                            Text("音效开关")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .tint(Color(hex: "#00F0FF"))
                        .onChange(of: settings.soundEnabled) { _ in onSettingsApplied() }

                        SliderRow(title: "主音量", value: $settings.soundVolume, range: 0.0...1.0, fmt: "%.0f%%", multiplier: 100)
                            .onChange(of: settings.soundVolume) { _ in onSettingsApplied() }

                        Button(role: .destructive) {
                            showResetConfirm = true
                        } label: {
                            HStack {
                                Image(systemName: "trash.fill")
                                Text("重置本地存档（清空皮肤/战绩）")
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Color(hex: "#FF2A55"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: "#FF2A55").opacity(0.14))
                            .cornerRadius(10)
                        }
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 520, maxHeight: 540)
            .background(Color(hex: "#0A1426", opacity: 0.96))
            .cornerRadius(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: "#00E676").opacity(0.55), lineWidth: 1.5))
            .padding(20)
        }
        .alert("确认重置存档？", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) {
                settings.resetAllData()
                onSettingsApplied()
            }
        } message: {
            Text("所有金币、已购买皮肤、配件和最高分将被重置为初始状态。")
        }
    }
}

private struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let fmt: String
    var multiplier: Double = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text(String(format: fmt, value * multiplier))
                    .font(.custom("Menlo-Bold", size: 12))
                    .foregroundColor(Color(hex: "#00F0FF"))
            }
            Slider(value: $value, in: range)
                .tint(Color(hex: "#00F0FF"))
        }
    }
}

// MARK: - Pause & Game Over

struct PauseMenuView: View {
    let isMultiplayer: Bool
    let onResume: () -> Void
    let onRestart: () -> Void
    let onOpenSettings: () -> Void
    let onMainMenu: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()

            VStack(spacing: 14) {
                Text("战局已暂停")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundColor(.white)
                    .padding(.bottom, 6)

                CyberCompactButton(title: "继续游戏", icon: "play.fill", accent: Color(hex: "#00E676"), action: onResume)
                if !isMultiplayer {
                    CyberCompactButton(title: "重新开始", icon: "arrow.counterclockwise", accent: Color(hex: "#00F0FF"), action: onRestart)
                }
                CyberCompactButton(title: "系统设置", icon: "gearshape.fill", accent: Color(hex: "#FFB800"), action: onOpenSettings)
                CyberCompactButton(title: isMultiplayer ? "退出房间返回主菜单" : "返回主菜单", icon: "house.fill", accent: Color(hex: "#FF2A55"), action: onMainMenu)
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(Color(hex: "#0A1426", opacity: 0.96))
            .cornerRadius(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: "#00F0FF").opacity(0.55), lineWidth: 1.5))
        }
    }
}

struct GameOverView: View {
    let score: Int
    let highScore: Int
    let wave: Int
    let kills: Int
    let headshots: Int
    let coinsEarned: Int
    let onRestart: () -> Void
    let onMainMenu: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.76).ignoresSafeArea()

            VStack(spacing: 18) {
                Text("作战失败")
                    .font(.custom("Futura-Bold", size: 32))
                    .foregroundColor(Color(hex: "#FF2A55"))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    StatTile(label: "得分", value: "\(score)", color: Color(hex: "#00F0FF"))
                    StatTile(label: "历史最高", value: "\(highScore)", color: Color(hex: "#FFB800"))
                    StatTile(label: "波次", value: "W\(wave)", color: .white)
                    StatTile(label: "击杀 / 爆头", value: "\(kills) / \(headshots)", color: Color(hex: "#FF2A85"))
                }

                HStack(spacing: 8) {
                    Image(systemName: "circle.hexagongrid.fill")
                        .foregroundColor(Color(hex: "#FFB800"))
                    Text("本局获得金币：+\(coinsEarned)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color(hex: "#FFB800"))
                }

                HStack(spacing: 12) {
                    CyberCompactButton(title: "再来一局", icon: "arrow.counterclockwise", accent: Color(hex: "#00F0FF"), action: onRestart)
                    CyberCompactButton(title: "返回主菜单", icon: "house.fill", accent: Color(hex: "#FF2A55"), action: onMainMenu)
                }
            }
            .padding(24)
            .frame(maxWidth: 420)
            .background(Color(hex: "#0A1426", opacity: 0.96))
            .cornerRadius(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: "#FF2A55").opacity(0.65), lineWidth: 1.5))
        }
    }
}

private struct StatTile: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
            Text(value)
                .font(.custom("Menlo-Bold", size: 18))
                .foregroundColor(color)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.35))
        .cornerRadius(10)
    }
}

// MARK: - Tactical In-Game HUD

struct TacticalHUDView: View {
    @ObservedObject var engine: GameEngine
    @ObservedObject var settings: GameSettings
    @ObservedObject var network: NetworkManager
    let showTouchControls: Bool

    private var connectionDotColor: Color {
        switch network.connectionState {
        case .connected: return Color(hex: "#00E676")
        case .connecting, .joining, .reconnecting: return Color(hex: "#FFB800")
        case .disconnected: return Color(hex: "#FF2A55")
        }
    }

    var body: some View {
        ZStack {
            // Damage red vignette
            if engine.hurtFlashStrength > 0.01 || engine.health < 30 {
                let alpha = max(engine.hurtFlashStrength * 0.45, engine.health < 30 ? 0.22 : 0.0)
                RoundedRectangle(cornerRadius: 0)
                    .stroke(Color(hex: "#FF2A55").opacity(alpha), lineWidth: 32)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Dynamic Crosshair
            ZStack {
                let spread: CGFloat = engine.isADS ? 4 : (engine.isSprintingUI ? 14 : 8)
                let color = engine.hitmarkerStrength > 0.1
                    ? (engine.hitmarkerIsHeadshot ? Color(hex: "#FF2A55") : Color(hex: "#FFB800"))
                    : Color(hex: "#00F0FF")

                Circle().fill(color).frame(width: 4, height: 4)
                Rectangle().fill(color).frame(width: 10, height: 2).offset(x: -(spread + 5))
                Rectangle().fill(color).frame(width: 10, height: 2).offset(x: spread + 5)
                Rectangle().fill(color).frame(width: 2, height: 10).offset(y: -(spread + 5))
                Rectangle().fill(color).frame(width: 2, height: 10).offset(y: spread + 5)

                if engine.hitmarkerStrength > 0.05 {
                    Image(systemName: "xmark")
                        .font(.system(size: engine.hitmarkerIsHeadshot ? 20 : 14, weight: .black))
                        .foregroundColor(engine.hitmarkerIsHeadshot ? Color(hex: "#FF2A55") : .white)
                        .opacity(engine.hitmarkerStrength)
                }
            }
            .allowsHitTesting(false)

            // HUD Corner Elements
            VStack {
                HStack(alignment: .top) {
                    // Top-left score / wave / coins
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(engine.isMultiplayerMatch ? (engine.isCoopMode ? "双人合作" : "PVP 决斗") : "波次 \(engine.wave)")
                                .font(.custom("Menlo-Bold", size: 12))
                                .foregroundColor(Color(hex: "#00F0FF"))
                            Text("得分 \(engine.score)")
                                .font(.custom("Menlo-Bold", size: 12))
                                .foregroundColor(.white)
                        }
                        HStack(spacing: 10) {
                            Label("\(engine.killsThisMatch)", systemImage: "scope")
                                .font(.custom("Menlo-Bold", size: 11))
                                .foregroundColor(Color(hex: "#FF2A85"))
                            Label("\(settings.coins)", systemImage: "circle.hexagongrid.fill")
                                .font(.custom("Menlo-Bold", size: 11))
                                .foregroundColor(Color(hex: "#FFB800"))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.45))
                    .cornerRadius(10)

                    Spacer()

                    // Top-center Multiplayer Status Panel
                    if engine.isMultiplayerMatch {
                        VStack(spacing: 4) {
                            HStack(spacing: 8) {
                                Text("房间 \(network.currentRoomCode)")
                                    .font(.custom("Menlo-Bold", size: 12))
                                    .foregroundColor(.white)
                                HStack(spacing: 4) {
                                    Circle().fill(connectionDotColor).frame(width: 8, height: 8)
                                    Text(network.connectionState.displayText)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(connectionDotColor)
                                }
                            }

                            if network.peerSummaries.isEmpty {
                                Text("等待其他玩家加入...")
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.65))
                            } else {
                                HStack(spacing: 8) {
                                    ForEach(network.peerSummaries) { peer in
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(peer.alive ? Color(hex: "#00E676") : Color(hex: "#FF2A55"))
                                                .frame(width: 7, height: 7)
                                            Text(peer.name)
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text(peer.alive ? "\(Int(peer.hp))HP" : "重生中")
                                                .font(.custom("Menlo-Bold", size: 9))
                                                .foregroundColor(peer.alive ? Color(hex: "#00F0FF") : Color(hex: "#FFB800"))
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.white.opacity(0.09))
                                        .cornerRadius(8)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.5))
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(connectionDotColor.opacity(0.5), lineWidth: 1))
                    }

                    Spacer()

                    // Leave spacer for touch pause button
                    Color.clear.frame(width: 56, height: 40)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                // Toast Notification
                if let toast = engine.toastMessage {
                    Text(toast)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.62))
                        .cornerRadius(14)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: engine.toastColorHex).opacity(0.8), lineWidth: 1.2))
                        .padding(.top, 8)
                }

                Spacer()

                // Bottom Bar: HP & Ammo
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("HP \(Int(engine.health))/\(Int(engine.maxHealth))")
                                .font(.custom("Menlo-Bold", size: 12))
                                .foregroundColor(.white)
                            if engine.isSprintingUI {
                                Text("SPRINT")
                                    .font(.custom("Menlo-Bold", size: 9))
                                    .foregroundColor(Color(hex: "#FFB800"))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color(hex: "#FFB800").opacity(0.2))
                                    .cornerRadius(4)
                            }
                        }
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.white.opacity(0.18))
                                .frame(width: 170, height: 9)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(engine.health > 35 ? Color(hex: "#00E676") : Color(hex: "#FF2A55"))
                                .frame(width: max(4, 170 * CGFloat(engine.health / max(1, engine.maxHealth))), height: 9)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.45))
                    .cornerRadius(10)

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 4) {
                            Text("\(engine.ammo)")
                                .font(.custom("Menlo-Bold", size: 22))
                                .foregroundColor(engine.ammo <= 6 ? Color(hex: "#FF2A55") : Color(hex: "#00F0FF"))
                            Text("/ \(engine.reserveAmmo)")
                                .font(.custom("Menlo-Bold", size: 13))
                                .foregroundColor(.white.opacity(0.7))
                        }
                        if engine.isReloading {
                            ProgressView(value: engine.reloadProgress)
                                .frame(width: 90)
                                .tint(Color(hex: "#FFB800"))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.45))
                    .cornerRadius(10)
                    .padding(.trailing, showTouchControls ? 204 : 0)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, showTouchControls ? 16 : 22)
            }
            .allowsHitTesting(false)

            // 3-Second Respawn Countdown Overlay (Multiplayer)
            if engine.isDeadInMultiplayer {
                ZStack {
                    Color.black.opacity(0.58).ignoresSafeArea()
                    VStack(spacing: 10) {
                        Text("已阵亡")
                            .font(.custom("Futura-Bold", size: 32))
                            .foregroundColor(Color(hex: "#FF2A55"))
                        Text("安全区重生倒计时")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.8))
                        Text("\(engine.respawnCountdown)")
                            .font(.custom("Menlo-Bold", size: 58))
                            .foregroundColor(Color(hex: "#00F0FF"))
                    }
                    .padding(30)
                    .background(Color(hex: "#0A1426", opacity: 0.9))
                    .cornerRadius(20)
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color(hex: "#FF2A55"), lineWidth: 2))
                }
                .allowsHitTesting(false)
            }
        }
    }
}
