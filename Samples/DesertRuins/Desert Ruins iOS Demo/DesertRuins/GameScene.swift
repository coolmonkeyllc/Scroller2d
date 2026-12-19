import AVFoundation
import GameController
import Scroller2d
import SpriteKit
import UIKit

/// Runs DesertRuins gameplay on Scroller2d's scene base and consumes its exported level models.
///
/// Scroller2d API usage in this type is called out with `Scroller2d API:` comments.
@MainActor
final class GameScene: AppSharedSceneBase, Scroller2dInputHandling {
    // The SDK retains its delegates. A weak forwarder avoids retaining the scene.
    @MainActor
    private final class SceneHooks: @preconcurrency SceneBaseCustomDelegate {
        weak var scene: GameScene?

        /// Keeps a non-owning link back to the game scene for Scroller2d lifecycle callbacks.
        init(_ scene: GameScene) { self.scene = scene }

        /// Forwards Scroller2d's scene-presentation callback to game startup.
        func didMoveScene(to view: SKView) { scene?.startScene() }
        /// Forwards Scroller2d's per-frame callback to gameplay simulation.
        func updateScene(_ time: TimeInterval) { scene?.step() }
        func didChangeSceneSuspension(isSuspended: Bool) {
            if isSuspended { scene?.releaseControls() }
        }
        func willRemoveScene(from view: SKView) { scene?.releaseControls() }
        func didReportSceneActorEvent(_ event: SceneActorEvent) {
            if case .damaged = event.kind { scene?.playSound(scene?.hitSound) }
            if case .died = event.kind, scene?.objectives.isComplete == true { scene?.finishLevel() }
        }
        func didCollectLevelPickup(_ collection: LevelPickupCollection) {
            scene?.collect(collection.pickup)
        }
        func didFailLevelSceneTransition(_ error: Error) {
            scene?.show(error.localizedDescription, persistent: true)
        }
        func didTransitionLevelScene(to index: Int) { scene?.enteredScene(index) }
        func didActivateCheckpoint(_ destination: CheckpointController.Destination) {
            scene?.lightBeacon(destination)
        }
        func didRequestRespawn(_ destination: CheckpointController.Destination) {
            scene?.respawnPlayer(destination)
        }
        /// Forwards Scroller2d's post-physics callback to camera and bounds cleanup.
        func didFinishSceneUpdate() {}
        /// Required Scroller2d hook; this demo does not use named editor callbacks.
        func manageSceneCallbacks(action: callbackType, function: String, object: Any?) {}
    }

    private enum Body {
        static let player = collisionTypes.humanPlayer.rawValue
        static let solid = collisionTypes.staticObjectBody.rawValue
        static let checkpoint: UInt32 = 4
        static let hazard = collisionTypes.objectCausesDamageAllSides.rawValue
        static let enemy = collisionTypes.enemyTouch.rawValue
    }

    private enum Control: Sendable { case left, right, up, down, jump, slash, restart, sound }
    let data: LevelData
    private let lens = SKCameraNode()
    private let hud = SKNode()
    var won: Bool { runController.outcome == .won }
    private let status = SKLabelNode(fontNamed: "Menlo-Bold")
    private let counter = SKLabelNode(fontNamed: "Menlo-Bold")
    private var buttons: [Control: VirtualButton<ObjectIdentifier>] = [:]
    private let keyboardBindings = KeyboardInputMap<Control>([
        .keyboardLeftArrow: .left, .keyboardA: .left, .keyboardRightArrow: .right, .keyboardD: .right,
        .keyboardUpArrow: .up, .keyboardW: .up, .keyboardDownArrow: .down, .keyboardS: .down,
		.keyboardSpacebar: .jump, .keyboardR: .restart, .keyboardM: .sound, .keyboardJ: .slash
    ])
    private let inputState = SceneInputController<Control>()
    var player: SKSpriteNode2dBase! { session?.hero }
    var climber: ClimbableAttachmentController? { player?.climbableAttachment }
    private var crossingPromptShown = false
    let gripOffset = CGVector(dx: 0, dy: 29)
    var guardian: SKSpriteNodeEnemy2dBase?
    private var attackDuration: TimeInterval = 0.42
    private var attackSound: GameSound?
    private var hitSound: GameSound?
    #if DEBUG && DESERT_RUINS_AUTOMATION
    let checks = DesertRuinsVerificationState()
    #endif

    /// Creates the Scroller2d-based scene, attaches SDK delegates, and builds exported level data.
    init(data: LevelData) throws {
        self.data = data
        // Scroller2d API: initialize `AppSharedSceneBase`, which forwards lifecycle and contact events.
        super.init(size: data.sceneSize)
        audio.directory = data.soundDirectory
        automaticallyPlayLevelSounds = data.audioEnabled
        onLevelAudioError = { NSLog("DesertRuins audio: %@", $0.localizedDescription) }
        if data.audioEnabled {
            do { try AVAudioSession.sharedInstance().setCategory(.ambient) }
            catch { NSLog("DesertRuins audio session: %@", error.localizedDescription) }
        }
        scaleMode = .aspectFill
        hudLayoutReferenceSize = CGSize(width: 720, height: 400)
        anchorPoint = data.level.settings.anchorPoint?.toCGPoint() ?? CGPoint(x: 0.5, y: 0.5)
        backgroundColor = SKColor(red: 0.23, green: 0.17, blue: 0.29, alpha: 1)
        addChild(lens)
        camera = lens
        attachHUD(hud, zPosition: 500)
        let hooks = SceneHooks(self)
        // Scroller2d API: install adapters for the SDK's lifecycle and physics-contact delegates.
        customDelegate = hooks
        contactDelegate = nil
        inputState.keyboard = keyboardBindings
        makeHUD()
        bindGameplayFeedback(to: status, options: [.checkpoints, .respawns]) { event in
            switch event {
            case .checkpoint: "CHECKPOINT SAVED"
            case .respawn(let destination): destination.checkpointID == nil ? "TRY AGAIN" : "RESPAWNED AT THE BEACON"
            default: nil
            }
        }
        try startLevel()
    }

    /// Prevents storyboard decoding because the scene requires validated `LevelData`.
    required init?(coder: NSCoder) { fatalError("Use init(data:)") }

    /// Configures gravity when Scroller2d presents the scene.
    private func startScene() {
        physicsWorld.gravity = CGVector(dx: 0, dy: -13)
    }

    private func playSound(_ sound: GameSound?, looping: Bool = false) {
        guard data.audioEnabled else { return }
        do { try audio.play(sound, looping: looping) }
        catch { NSLog("DesertRuins audio: %@", error.localizedDescription) }
    }

    private var session: LevelSession?
    private func startLevel() throws {
        var options = LevelSessionOptions()
        options.cameraLookAhead = CGVector(dx: 90, dy: 0)
        options.groundCollisionTopInset = 2
        options.constrainsHero = true
        options.heroUsesBodyBounds = true
        options.horizontalBoundsStartAtSceneEdge = true
        options.playsMusic = data.audioEnabled
        options.playsLevelSounds = data.audioEnabled
        levelAssetNaming = .categorized
        levelAssetFiltering = .nearest
        inputState.pollsGamepad = true
        inputState.gamepadBindings = [.left: .left, .right: .right, .up: .up, .down: .down, .a: .jump]
        session = try configureLevelSession(
            resources: data.resources, playerNamed: { _ in "Explorer start" }, input: inputState,
            movement: .platform(left: .left, right: .right, jump: .jump), options: options, camera: lens,
            onJump: { [weak self] support in
                #if DEBUG && DESERT_RUINS_AUTOMATION
                if let self, self.checks.smokeTest, support?.kind == .bridge { self.checks.testBridgeJumped = true }
                #endif
            },
            platformInput: { [weak self] _ in self?.platformInput() ?? .init(allowsJump: false) },
            configureHero: { hero in
                guard let bounds = hero.configuredBodyBounds else { throw LevelError.invalid("Explorer physics body") }
                hero.groundTracking = GroundTrackingProperties(bodyBounds: bounds)
            }, checkpointCategory: Body.checkpoint,
            spawnPosition: { [unowned self] position in
                let x = position.x - 8
                let footY = self.player?.groundTracking?.bodyBounds.minY ?? 0
                return self.groundSurfaceY(at: x).map { CGPoint(x: x, y: $0 - footY + 2) }
            },
            save: { [weak self] index in
                index == 0 && self?.guardian == nil ? Data([1]) : nil
            }, restore: { [weak self] _, state in
                if state == Data([1]) {
                    self?.guardian?.removeFromParent()
                    self?.guardian = nil
                }
                self?.checkpointController.restoreCheckpointAppearance()
            },
            didInstall: { [weak self] assembly, node, index in
                self?.installScene(assembly, hero: node, index: index)
            })
    }

    private func installScene(_ assembly: LevelAssemblyHelper.Result, hero: SKSpriteNode2dBase, index: Int) {
        hud.isHidden = false
        inputState.reset()
        let player = hero
        let sounds = hero.characterProperties?.soundEffects
        attackSound = sounds?.first { $0.soundType == "attack" }
        hitSound = sounds?.first { $0.soundType == "touch" }
        if let frames = try? hero.configuredActionFrames(.attack, in: self, filtering: .nearest) {
            attackDuration = Double(frames.frames.count) * frames.frameTime
        }
        guardian = assembly.characters.first
        guardian?.isUserInteractionEnabled = false
        // Fill the view while retaining authored world coordinates. HUD layout uses the safe area.
        scaleMode = .aspectFill
        bindClimbingHero(player, handOffset: gripOffset) { [weak self] in
            self?.climbingInput() ?? .init()
        }.onEvent = { [weak self] event in self?.handleClimbEvent(event) }
        for obstacle in assembly.obstacles { obstacle.isUserInteractionEnabled = false }
        backgroundColor = index == 0 ? SKColor(red: 0.23, green: 0.17, blue: 0.29, alpha: 1)
            : SKColor(red: 0.07, green: 0.08, blue: 0.15, alpha: 1)
        CheckpointController.respawn(player, at: hero.position)
        resetPlayerActions(player)
        bindDamageContacts(to: player, categories: Body.hazard | Body.enemy) { [weak self] event in
            #if DEBUG && DESERT_RUINS_AUTOMATION
            if let self, self.checks.smokeTest {
                NSLog("DESERTRUINS_TEST_CONTACT %@ x=%.1f y=%.1f", event.source.name ?? "guardian",
                      event.hero.position.x, event.hero.position.y)
            }
            #endif
        }
        snapCameraToTarget()
        show(index == 0 ? "DESERT RUINS  •  REACH THE RELIC" : "UNDERGROUND  •  FOLLOW THE PASSAGE TO THE HATCH")
        NSLog("DESERTRUINS_LEVEL_READY ground=%d coins=%d checkpoint=%@ guardian=%@",
              assembly.ground.surfaces.count, statistics.totalCoins, checkpointController.placements.isEmpty ? "missing" : "loaded", guardian == nil ? "missing" : "loaded")
    }


    private func platformInput() -> PlatformGameplayInput {
        var input = inputState.platformInput(left: .left, right: .right, jump: .jump,
            allowsJump: !won && !checkpointController.hasPendingRespawn)
        #if DEBUG && DESERT_RUINS_AUTOMATION
        if checks.smokeTest { input.axis = checks.testDirection }
        #endif
        if won { input.axis = 0 }
        return input
    }

    private var activeDefinition: Level {
        guard let index = activeLevelSceneIndex, let levels = data.config.levels,
              levels.indices.contains(index) else { return data.level }
        return levels[index]
    }

    private func enteredScene(_ index: Int) {
        #if DEBUG && DESERT_RUINS_AUTOMATION
        if checks.routeTest { verifyArrival(index) }
        #endif
    }

    /// Uses Scroller2d's character helper to create the configured enemy AI node.
    /// Advances movement, respawning, combat, enemy AI, and animation for one frame.
    func step() {
        if inputState.consumePress(.sound) { toggleSound() }
        if inputState.consumePress(.restart) { reset() }
		if inputState.consumePress(.slash) { slash() }
        guard player.physicsBody != nil else { return }
        #if DEBUG && DESERT_RUINS_AUTOMATION
        if checks.smokeTest { verifyGameplay(at: clock.elapsedPlayTime) }
        if checks.routeTest { verifyRouteSetup() }
        #endif
        if !won, player.position.y < -size.height * 0.7, checkpointController.requestRespawn() {
            reportActorEvent(.died, actor: player)
        }
        guard !checkpointController.hasPendingRespawn else { return }
        if !crossingPromptShown, let first = climbableSpans.first,
           let point = first.point(at: 0, in: self),
           player.position.x >= point.x - 220, player.position.x < point.x {
            crossingPromptShown = true
            show("JUMP TOWARD THE ROPE TO GRAB")
        }
        if let enemy = guardian,
           !player.configuredMeleeHits(in: [enemy], at: clock.elapsedPlayTime).isEmpty,
           enemy.applyConfiguredDamage(player.actorGameplay?.melee?.damage ?? 1, source: player,
                                       at: clock.elapsedPlayTime) > 0,
           enemy.health?.current == 0 {
            enemy.physicsBody = nil
            enemy.removeAllActions()
            enemy.run(.sequence([.fadeOut(withDuration: 0.18), .removeFromParent()]))
            guardian = nil
        }
        if !won { guardian?.update() }
    }

    private func climbingInput() -> ClimbableAttachmentController.Input {
        if climber?.isAttached == true {
            let up = inputState.isHeld(.up)
            let down = inputState.isHeld(.down)
            var axis: CGFloat = (down ? 1 : 0) - (up ? 1 : 0)
            #if DEBUG && DESERT_RUINS_AUTOMATION
            if checks.smokeTest { axis = checks.testClimb }
            #endif
            let boost: CGVector? = player.platformMovement?.hasBufferedJump(at: clock.elapsedPlayTime) == true ? CGVector(dx: player.xScale * 235, dy: 480) : nil
            return .init(axis: axis, jumpBoost: boost)
        }
        #if DEBUG && DESERT_RUINS_AUTOMATION
        // During the smoke run, deliberately miss the first rope once.
        if checks.smokeTest, checks.testStage == 7, statistics.respawnCount == 1 { return .init() }
        #endif
        return .init(canGrab: !player.isGrounded)
    }

    private func handleClimbEvent(_ event: ClimbableAttachmentController.Event) {
        player.platformMovement?.clearJump()
        switch event {
        case .grabbed:
            player.platformMovement?.preservesAirMomentum = false
            player.meleeAttack?.reset()
            try? player.playConfiguredAction(.jump, filtering: .nearest)
            show("UP / DOWN TO CLIMB  •  JUMP TO RELEASE")
        case .released(let release):
            player.platformMovement?.preservesAirMomentum = release.launchVelocity != .zero
            #if DEBUG && DESERT_RUINS_AUTOMATION
            if checks.smokeTest, climbableSpans.indices.contains(checks.testRopeJumps),
               release.span === climbableSpans[checks.testRopeJumps] {
                checks.testRopeJumps += 1
            }
            #endif
        case .detached:
            player.platformMovement?.preservesAirMomentum = false
        @unknown default:
            break
        }
        updateClimbControls()
    }

    private func updateClimbControls(attached override: Bool? = nil) {
        let attached = override ?? (climber?.isAttached == true)
        buttons[.up]?.node.isHidden = !attached
        buttons[.down]?.node.isHidden = !attached
        if !attached {
            inputState.clearActions { source, action in
                if case .touch = source { return action == .up || action == .down }
                return false
            }
        }
    }

    /// Clears transient movement and attack state after a spawn.
    private func resetPlayerActions(_ player: SKSpriteNode2dBase) {
        crossingPromptShown = false
        updateClimbControls(attached: false)
        player.resetForRespawn(at: clock.elapsedPlayTime)
    }

    func jump() { player.platformMovement?.bufferJump(at: clock.elapsedPlayTime) }

    func slash() {
        guard !won, climber?.isAttached != true,
              player.beginConfiguredMelee(at: clock.elapsedPlayTime,
                  animationDuration: attackDuration) else { return }
        playSound(attackSound)
    }

    /// Handles contacts that can damage the hero.
    private func collect(_ pickup: LevelPickup) {
        if objectives.isComplete { finishLevel() }
    }

    private func lightBeacon(_ destination: CheckpointController.Destination) {
        guard let id = destination.checkpointID else { return }
        checkpointController.animateCheckpoint(id, from: activeDefinition.checkpoints?.animateFromImage ?? 0)
        #if DEBUG && DESERT_RUINS_AUTOMATION
        if checks.smokeTest { NSLog("DESERTRUINS_CHECKPOINT_ACTIVATED x=%.1f", destination.position.x) }
        #endif
    }

    private func respawnPlayer(_ destination: CheckpointController.Destination) {
        resetPlayerActions(player)
        #if DEBUG && DESERT_RUINS_AUTOMATION
        if checks.smokeTest {
            precondition(player.position == destination.position && player.physicsBody?.velocity == .zero)
            precondition(statistics.collectedCoins == levelPickups.filter { $0.kind == .coin && $0.node.parent == nil }.count)
            if statistics.respawnCount == 2 { precondition(statistics.collectedCoins > 0) }
            NSLog("DESERTRUINS_RESPAWNED x=%.1f", player.position.x)
        }
        #endif
    }

    /// Reports the sample's win and supplies the values for its configured results screen.
    private func finishLevel() {
        guard finishLevel(with: .won,
                          values: statistics.resultValues(),
                          minimumZPosition: hud.zPosition + 1,
                          texture: { [unowned self] in self.levelTexture($0, category: .levelEnd) }) else { return }
        releaseControls()
        player.physicsBody?.velocity.dx = 0
        hud.isHidden = levelResultsNode != nil
        if !hud.isHidden {
            show("RELIC RECOVERED  •  TAP RESET TO PLAY AGAIN", persistent: true)
        }
    }

    /// Creates status labels and touch controls fixed to the camera.
    private func makeHUD() {
        /// Applies shared HUD styling and attaches the label to the overlay.
        func label(_ node: SKLabelNode, size: CGFloat) {
            node.fontSize = size
            node.fontColor = SKColor(red: 1, green: 0.91, blue: 0.73, alpha: 1)
            hud.addChild(node)
        }
        label(status, size: 18)
        label(counter, size: 14)
        layoutHUD(status, at: .top, offset: CGPoint(x: 0, y: -61))
        layoutHUD(counter, at: .top, offset: CGPoint(x: 0, y: -27))
        bindHUD(counter) { [weak self] stats, _ in
            "COINS \(stats.collectedCoins)/\(stats.totalCoins)   •   BEACON \(self?.levelCheckpointDestination?.checkpointID != nil ? "LIT" : "UNLIT")"
        }
        addButton(.left, "◀", at: .bottomLeft, offset: CGPoint(x: 51, y: 49))
        addButton(.right, "▶", at: .bottomLeft, offset: CGPoint(x: 138, y: 49))
        addButton(.up, "▲ UP", at: .bottomLeft, offset: CGPoint(x: 231, y: 49))
        addButton(.down, "▼ DOWN", at: .bottomLeft, offset: CGPoint(x: 320, y: 49))
        updateClimbControls()
		addButton(.slash, "SLASH", at: .bottomRight, offset: CGPoint(x: -230, y: 49))
        addButton(.jump, "JUMP", at: .bottomRight, offset: CGPoint(x: -143, y: 49))
        addButton(.restart, "RESET", at: .topRight, offset: CGPoint(x: -49, y: -29), compact: true)
        addButton(.sound, "SOUND", at: .topLeft, offset: CGPoint(x: 49, y: -29), compact: true)
    }

    /// Creates one touch-control button and records the control it represents.
    private func addButton(_ control: Control, _ title: String, at anchor: HUDAnchor,
                           offset: CGPoint, compact: Bool = false) {
        let button = VirtualButton<ObjectIdentifier>(size: CGSize(width: compact ? 82 : 78, height: compact ? 40 : 72),
                              cornerRadius: compact ? 12 : 21)
        let box = button.node
        box.lineWidth = 1.5
        box.strokeColor = SKColor(red: 1, green: 0.79, blue: 0.58, alpha: 0.72)
        box.fillColor = SKColor(red: 0.17, green: 0.12, blue: 0.24, alpha: 0.84)
        let label = GameHUD.label(title, font: "Menlo-Bold", size: compact ? 12 : 16)
        box.addChild(label)
        hud.addChild(box)
        layoutHUD(box, at: anchor, offset: offset)
        buttons[control] = button
    }

    /// Displays a status message, optionally fading it after a short delay.
    private func show(_ message: String, persistent: Bool = false) {
        GameHUD.show(message, on: status, duration: persistent ? nil : 2.4)
    }

    /// Hit-tests a touch against the camera-attached control buttons.
    private func control(for touch: UITouch) -> Control? {
        let point = touch.location(in: hud)
        return buttons.first { !$0.value.node.isHidden && $0.value.node.frame.contains(point) }?.key
    }

    /// Starts touch controls or activates replay on the results screen.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if levelResultsNode != nil {
            for touch in touches where replay(at: touch.location(in: self)) { break }
            return
        }
        for touch in touches {
            guard let input = control(for: touch) else { continue }
            buttons[input]?.setPressed(true, for: ObjectIdentifier(touch))
            switch input {
            case .left, .right, .up, .down: inputState.setAction(input, for: .touch(ObjectIdentifier(touch)))
            case .jump: inputState.setAction(.jump, for: .touch(ObjectIdentifier(touch)))
            case .slash: slash()
            case .restart: reset()
            case .sound: toggleSound()
            }
        }
    }

    /// Transfers or releases direction as a finger moves between buttons.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            let target = control(for: touch)
            for (key, button) in buttons { button.setPressed(key == target, for: id) }
            if let next = target, [.left, .right, .up, .down].contains(next) {
                inputState.setAction(next, for: .touch(id))
            } else {
                inputState.setAction(nil, for: .touch(id))
            }
        }
    }

    /// Releases directional controls associated with ended touches.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            for button in buttons.values { button.setPressed(false, for: id) }
            inputState.setAction(nil, for: .touch(id))
        }
    }

    /// Releases cancelled touches through the normal ending path.
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    /// Rebuilds the scene from the already-loaded Scroller2d data models.
    func reset() {
        if runController.phase == .finished {
            replay()
            return
        }
        do {
            try startLevel()
        } catch {
            show(error.localizedDescription, persistent: true)
        }
    }

    @discardableResult
    func replay(at point: CGPoint? = nil) -> Bool {
        do {
            let replayed = try replayLevel(at: point)
                return replayed
        } catch {
            hud.isHidden = false
            show(error.localizedDescription, persistent: true)
            return false
        }
    }

    /// Toggles audio and updates the sound button caption.
    private func toggleSound() {
        audio.isMuted.toggle()
        (buttons[.sound]?.node.children.first as? SKLabelNode)?.text = audio.isMuted ? "MUTED" : "SOUND"
    }

    /// Stops frame updates, input, actions, and audio when the simulator scene disconnects.
    func willStopHosting() {
        removeAllActions()
        session?.hero?.parent?.removeAllActions()
    }

    /// Clears held touch and keyboard movement when input focus is lost.
    func releaseControls() {
        for button in buttons.values { button.reset() }
        inputState.reset()
    }

}
