import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings: GameSettings
    @StateObject private var engine: GameEngine
    @ObservedObject private var network = NetworkManager.shared

    @State private var showingMultiplayerLobby = false
    @State private var showingArmory = false
    @State private var showingSettings = false
    @State private var userRequestedPointerLock = true

    init() {
        let s = GameSettings()
        _settings = StateObject(wrappedValue: s)
        _engine = StateObject(wrappedValue: GameEngine(settings: s))
    }

    private var anyModalOpen: Bool {
        showingMultiplayerLobby || showingArmory || showingSettings
    }

    private var shouldShowTouchControls: Bool {
        engine.phase == .playing &&
        !anyModalOpen &&
        settings.shouldUseTouchControls(hasExternalMouse: engine.hasExternalMouse)
    }

    private var shouldLockPointer: Bool {
        engine.phase == .playing &&
        !anyModalOpen &&
        !settings.shouldUseTouchControls(hasExternalMouse: engine.hasExternalMouse) &&
        userRequestedPointerLock
    }

    var body: some View {
        ZStack {
            // 3D SceneKit Viewport
            GameViewContainer(
                engine: engine,
                graphicsQuality: settings.graphicsQuality,
                isPointerLocked: shouldLockPointer,
                isPlaying: engine.phase == .playing,
                onTapToLock: {
                    if !settings.shouldUseTouchControls(hasExternalMouse: engine.hasExternalMouse) && engine.phase == .playing {
                        userRequestedPointerLock = true
                    }
                }
            )
            .ignoresSafeArea()

            // In-game HUD & Touch Controls
            if engine.phase == .playing {
                TacticalHUDView(
                    engine: engine,
                    settings: settings,
                    network: network,
                    showTouchControls: shouldShowTouchControls
                )

                if shouldShowTouchControls {
                    TouchControlsView(
                        engine: engine,
                        settings: settings,
                        onPauseTapped: {
                            engine.pauseGame()
                        }
                    )
                }
            }

            // Main Menu
            if engine.phase == .menu && !anyModalOpen {
                MainMenuView(
                    settings: settings,
                    hasExternalMouse: engine.hasExternalMouse,
                    onStartSinglePlayer: {
                        userRequestedPointerLock = true
                        engine.startSinglePlayerGame()
                    },
                    onOpenMultiplayer: {
                        showingMultiplayerLobby = true
                    },
                    onOpenArmory: {
                        showingArmory = true
                    },
                    onOpenSettings: {
                        showingSettings = true
                    }
                )
            }

            // Pause Menu
            if engine.phase == .paused && !showingSettings {
                PauseMenuView(
                    isMultiplayer: engine.isMultiplayerMatch,
                    onResume: {
                        userRequestedPointerLock = true
                        engine.resumeGame()
                    },
                    onRestart: {
                        userRequestedPointerLock = true
                        engine.startSinglePlayerGame()
                    },
                    onOpenSettings: {
                        showingSettings = true
                    },
                    onMainMenu: {
                        engine.returnToMenu()
                    }
                )
            }

            // Game Over Screen
            if engine.phase == .gameOver {
                GameOverView(
                    score: engine.score,
                    highScore: settings.highScore,
                    wave: engine.wave,
                    kills: engine.killsThisMatch,
                    headshots: engine.headshotsThisMatch,
                    coinsEarned: engine.coinsEarnedThisMatch,
                    onRestart: {
                        userRequestedPointerLock = true
                        engine.startSinglePlayerGame()
                    },
                    onMainMenu: {
                        engine.returnToMenu()
                    }
                )
            }

            // Modal Overlays
            if showingMultiplayerLobby {
                MultiplayerLobbyView(
                    settings: settings,
                    onClose: {
                        showingMultiplayerLobby = false
                    },
                    onJoinRoom: { roomCode, mode in
                        showingMultiplayerLobby = false
                        userRequestedPointerLock = true
                        engine.startMultiplayerGame(roomCode: roomCode, mode: mode)
                    }
                )
            }

            if showingArmory {
                ArmoryView(
                    settings: settings,
                    onClose: {
                        showingArmory = false
                    },
                    onAppearanceChanged: {
                        engine.refreshWeaponAndMechAppearance()
                    }
                )
            }

            if showingSettings {
                SettingsPanelView(
                    settings: settings,
                    hasExternalMouse: engine.hasExternalMouse,
                    onClose: {
                        showingSettings = false
                    },
                    onSettingsApplied: {
                        engine.refreshWeaponAndMechAppearance()
                        engine.refreshConnectedControllers()
                    }
                )
            }
        }
        .onChange(of: scenePhase) {_, newPhase in
            if newPhase == .background || newPhase == .inactive {
                engine.clearAllInputs()
                settings.saveNow()
            }
        }
        .onChange(of: settings.controlMode) { _ in
            engine.refreshConnectedControllers()
        }
        .ignoresSafeArea()
    }
}
