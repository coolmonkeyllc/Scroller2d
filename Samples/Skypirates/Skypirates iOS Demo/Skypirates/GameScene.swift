// Copyright (c) 2026 Cool Monkey LLC
// SPDX-License-Identifier: MIT
// Demo Swift source only; see ../LICENSE.

import GameController
import SpriteKit
import UIKit
import Scroller2d

/// A free-roaming sample. World coordinates remain stable: the camera makes scenery
/// scroll opposite to flight on both axes. No horizontal terrain assembly is required.
@MainActor
final class GameScene: AppSharedSceneBase, Scroller2dInputHandling {
    @MainActor private final class Hooks: @preconcurrency SceneBaseCustomDelegate {
        weak var game: GameScene?
        init(_ game: GameScene) { self.game = game }
        func didMoveScene(to view: SKView) {}
        func didChangeSceneSuspension(isSuspended: Bool) {
            if isSuspended { game?.releaseControls() }
        }
        func willRemoveScene(from view: SKView) { game?.releaseControls() }
        func didActivateCheckpoint(_ destination: CheckpointController.Destination) {
            game?.activateRallyBeacon(destination)
        }
        func didRequestRespawn(_ destination: CheckpointController.Destination) {
            game?.respawnPilot(destination)
        }
        func didReportSceneActorEvent(_ event: SceneActorEvent) {
            game?.handleActorEvent(event)
        }
        func updateScene(_ time: TimeInterval) { game?.step() }
        func didFinishSceneUpdate() { game?.finishFrame() }
        func didResolveProjectileImpact(_ impact: ProjectileImpact) { game?.projectileImpact(impact) }
        func manageSceneCallbacks(action: callbackType, function: String, object: Any?) {}
    }
    private enum Mask {
        static let player: UInt32 = 1, enemy: UInt32 = 2, checkpoint: UInt32 = 16
    }
    struct Enemy {
        let node: SKSpriteNode2dBase
        let ship: Bool
    }
    private let data: LevelData
    private let world = SKNode()
    let lens = SKCameraNode(), hud = SKNode()
    private var session: LevelSession?
    var player: SKSpriteNode2dBase! { session?.hero }
    private var playerAutoFire: Bool { player?.projectileWeapons.first?.automaticFire ?? false }
    var enemies: [Enemy] = []
    let projectiles = SKNode()
    private var rallyHintUntil: TimeInterval = 0

    lazy var totalTargets = data.resources.visibleObstacles.filter { ["raider", "ship"].contains($0.elementName) }.count
    enum Action: Hashable, Sendable { case left, right, up, down, fire, rocket, homingRocket, restart, toggleAutoFire }
    private let weaponActions: [Action] = [.fire, .rocket, .homingRocket]
    private var pendingRocketShots: Set<Action> = []
    let inputState = SceneInputController<Action>()
    let stick = VirtualJoystick<ObjectIdentifier>(radius: 42, baseRadius: 58, knobRadius: 25)
    private let fireButton = SKShapeNode(circleOfRadius: 45)
    private let rocketButton = SKShapeNode(rectOf: CGSize(width: 86, height: 56), cornerRadius: 13)
    private let homingButton = SKShapeNode(rectOf: CGSize(width: 86, height: 56), cornerRadius: 13)
    private let autoButton = SKShapeNode(rectOf: CGSize(width: 94, height: 28), cornerRadius: 9)
    private let restartButton = SKShapeNode(rectOf: CGSize(width: 92, height: 32), cornerRadius: 10)
    let titleLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let statusLabel = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let scoreLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let hint = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let minimapDot = SKShapeNode(circleOfRadius: 3)
    private let minimap = SKShapeNode(rectOf: CGSize(width: 100, height: 100), cornerRadius: 12)
    #if DEBUG && SKY_PIRATES_AUTOMATION
    let checks = SkyPiratesVerificationState()
    #endif

    init(data: LevelData) throws {
        self.data = data
        super.init(size: data.sceneSize)
        clock.maximumDeltaTime = 1.0 / 20
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .aspectFill
        hudLayoutReferenceSize = CGSize(width: 720, height: 400)
        backgroundColor = UIColor(red: 0.015, green: 0.56, blue: 0.65, alpha: 1)
        physicsWorld.gravity = .zero
        addChild(world); addChild(lens); camera = lens
        attachHUD(hud, zPosition: 1000)
        // Scroller2d API: weak adapter avoids the SDK's retained delegates owning the scene.
        let hooks = Hooks(self); customDelegate = hooks; contactDelegate = nil
        inputState.keyboard = KeyboardInputMap([
            .keyboardLeftArrow: .left, .keyboardA: .left, .keyboardRightArrow: .right, .keyboardD: .right,
            .keyboardUpArrow: .up, .keyboardW: .up, .keyboardDownArrow: .down, .keyboardS: .down,
            .keyboardR: .restart
        ])
        makeHUD()
        bindGameplayFeedback(to: hint, options: [.checkpoints, .respawns], duration: nil) { event in
            switch event {
            case .checkpoint: "RALLY BEACON SAVED"
            case .respawn(let destination): destination.checkpointID == nil ? "BACK AT LAUNCH POINT" : "BACK AT THE RALLY BEACON"
            default: nil
            }
        }
        try rebuild()
        beginRun(objectiveRules: data.resources.objectiveRules)
    }
    required init?(coder: NSCoder) { fatalError("Use init(data:)") }

    private func rebuild() throws {
        releaseControls(); world.removeAllChildren(); enemies.removeAll(); projectiles.removeAllChildren()
        world.addChild(projectiles)
        hud.isHidden = false
        rallyHintUntil = 0
        #if DEBUG && SKY_PIRATES_AUTOMATION
        checks.shotsFired = 0; checks.hits = 0; checks.contacts = 0; checks.hostileImpacts = 0
        checks.travelled = .zero; checks.cameraTravelled = .zero; checks.smokeReported = false
        #endif
        // Deterministic ocean details make motion and direction readable.
        for row in -10...10 {
            for col in -10...10 {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: -15, y: 0)); path.addQuadCurve(to: CGPoint(x: 15, y: 0), control: CGPoint(x: 0, y: 5))
                let ripple = SKShapeNode(path: path)
                ripple.strokeColor = UIColor(white: 1, alpha: 0.12); ripple.lineWidth = 2
                ripple.position = CGPoint(x: col * 155 + (row % 2) * 55, y: row * 155)
                world.addChild(ripple)
            }
        }
        var options = LevelSessionOptions()
        options.cameraSmoothing = 7
        options.cameraLookAheadProvider = { target in
            let forward = FlightMovement.direction(target.zRotation)
            return CGVector(dx: forward.x * 70, dy: forward.y * 70)
        }
        options.playsMusic = false
        inputState.gamepadBindings = [.up: .up, .down: .down, .left: .left, .right: .right]
        session = try configureLevelSession(
            resources: data.resources, playerNamed: { _ in "Pilot" }, world: { [data] _ in data.bounds },
            input: inputState, movement: .flight(left: .left, right: .right, up: .up, down: .down,
                                            bounds: data.bounds.playableBounds), options: options, camera: lens,
            flightEnabled: { [weak self] in
                guard let self, let hero = self.player else { return false }
                return hero.health?.isRecovering(at: self.clock.elapsedPlayTime) != true
            },
            flightInput: testFlightInput,
            makeHero: { [unowned self] resources, entry, scene in
                let pilot = try resources.character(for: entry)
                guard let weaponSettings = pilot.projectiles, !weaponSettings.isEmpty else {
                    throw self.missingProjectile(for: entry.elementName)
                }
                let node = try resources.makeActor(for: entry, in: scene,
                    texture: scene.levelTexture(pilot.image ?? "hero_plane", category: .characters))
                if node.size == .zero { node.size = CGSize(width: 124, height: 124) }
                return node
            },
            assemble: { [unowned self] resources, scene, hero, _, bounds in
                self.enemies.removeAll()
                return try LevelAssemblyHelper.buildWorld(
                    resources: resources, scene: scene, target: hero,
                    configureObstacle: { $0.allowedTimesToHit = nil },
                    didCreateObstacle: { try self.configureObstacle($0, model: $1) },
                    includeCharacter: { _ in false },
                    backgroundBounds: bounds.worldBounds)
            }, checkpointCategory: Mask.checkpoint,
            spawnPosition: { [data] position in data.bounds.isPlayable(position) ? position : nil },
            parent: world,
            didInstall: { [weak self] assembly, hero, _ in
                self?.installFlight(assembly, hero: hero)
            })
        refreshFlightHint()
        refreshHUD()
    }

    private func installFlight(_ assembly: LevelAssemblyHelper.WorldResult, hero: SKSpriteNode2dBase) {
        let player = hero
        for node in assembly.obstacles {
            // Obstacle creation registers game-specific behavior during assembly.
            if node.obstacleProperties?.elementName == "cloud" {
                let speed = node.floatProperty("parallaxSpeed", default: 0.18)
                addParallaxLayer(ParallaxLayer(nodes: [node], factor: CGVector(dx: speed, dy: speed)))
            }
        }
        addPropeller(to: player)
        bindDamageContacts(to: player, categories: Mask.enemy) { [weak self] _ in
            #if DEBUG && SKY_PIRATES_AUTOMATION
            self?.checks.contacts += 1
            #endif
        }
        snapCameraToTarget()
        refreshFlightHint()
        refreshHUD()
        #if DEBUG && SKY_PIRATES_AUTOMATION
        let patrolCooldowns = enemies.filter(\.ship).map { $0.node.obstacleProperties?.rangedAttack?.cooldown.map { String(format: "%g", Double($0)) } ?? "default" }
        NSLog("SKYPIRATES_READY enemies=%d follow=both patrolCooldowns=%@", enemies.count,
              patrolCooldowns.joined(separator: ","))
        #else
        NSLog("SKYPIRATES_READY enemies=%d follow=both", enemies.count)
        #endif
    }

    private func activateRallyBeacon(_ destination: CheckpointController.Destination) {
        guard let id = destination.checkpointID, let beacon = checkpointController.placements[id]?.node else { return }
        beacon.color = .systemMint
        beacon.colorBlendFactor = 0.42
        beacon.run(.pulse())
        rallyHintUntil = clock.elapsedPlayTime + 2.4
        refreshHUD()
    }

    /// Uses only the saved position. The plane retains its current heading.
    private func respawnPilot(_ destination: CheckpointController.Destination) {
        #if DEBUG && SKY_PIRATES_AUTOMATION
        let previousHeading = player.zRotation
        #endif
        releaseControls()
        player.removeAction(forKey: "damage")
        player.alpha = 1
        player.isHidden = false
        player.resetForRespawn(at: clock.elapsedPlayTime)
        rallyHintUntil = clock.elapsedPlayTime + 2.4
        refreshHUD()

        #if DEBUG && SKY_PIRATES_AUTOMATION
        if checks.checkpointTest {
            precondition(player.position == destination.position)
            precondition(abs(player.zRotation - previousHeading) < 0.0001)
            precondition(player.physicsBody?.velocity == .zero)
            precondition(player.health?.current == 100 && enemies.count == totalTargets && runController.phase != .finished)
            if checks.checkpointTestStage == 1 {
                precondition(destination.checkpointID == nil && destination.position == .zero)
                checks.checkpointTestStage = 2
                NSLog("SKYPIRATES_LAUNCH_RESPAWN_PASSED")
            } else if checks.checkpointTestStage == 3 {
                precondition(destination.checkpointID != nil && destination.position.y == 210 && abs(player.zRotation) > 0.1)
                checks.checkpointTestStage = 4
                NSLog("SKYPIRATES_RALLY_RESPAWN_PASSED x=%.0f y=%.0f heading=%.2f",
                      player.position.x, player.position.y, player.zRotation)
            }
        }
        #endif
    }

    private func refreshFlightHint() {
        defer { GameHUD.show(hint.text ?? "", on: hint, duration: nil) }
        if !checkpointController.placements.isEmpty, checkpointController.destination.checkpointID == nil {
            hint.text = "FLY THROUGH THE RALLY BEACON TO SAVE A RESPAWN POINT"
        } else {
            hint.text = playerAutoFire ? "STEER ANY DIRECTION  ·  AUTO FIRE ON" : "HOLD FIRE OR SPACE FOR BULLETS"
        }
    }

    private func configureObstacle(_ node: SKSpriteNode2dBase, model: Obstacle) throws {
        node.allowedTimesToHit = model.allowedTimesToHit ?? 1
        node.hitsRemaining = node.allowedTimesToHit
        node.isUserInteractionEnabled = false
        let kind = model.elementName ?? ""
        guard kind == "raider" || kind == "ship" else { return }
        let ship = kind == "ship"
        if !ship {
            node.color = UIColor(red: 0.85, green: 0.20, blue: 0.17, alpha: 1)
            node.colorBlendFactor = 0.65
            addPropeller(to: node)
        }
        guard !node.projectileWeapons.isEmpty else { throw missingProjectile(for: kind) }
        guard model.rangedAttack != nil,
              let attackRange = model.targetDistances?.attack?.toCGPoint().x, attackRange > 0 else {
            throw NSError(domain: "Skypirates", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "Missing ranged attack settings for \(kind)"
            ])
        }
        enemies.append(Enemy(node: node, ship: ship))
    }

    private func missingProjectile(for element: String) -> NSError {
        NSError(domain: "Skypirates", code: 3, userInfo: [
            NSLocalizedDescriptionKey: "Missing projectile settings for \(element)"
        ])
    }

    private func addPropeller(to plane: SKSpriteNode) {
        let shadow = SKSpriteNode(texture: plane.texture, size: plane.size)
        shadow.color = .black; shadow.colorBlendFactor = 1; shadow.alpha = 0.18
        shadow.position = CGPoint(x: 12, y: -15); shadow.zPosition = -1
        plane.addChild(shadow)
        let prop = SKSpriteNode(texture: data.propellerFrames()[0], size: CGSize(width: 52, height: 12))
        prop.position = CGPoint(x: 0, y: plane.size.height * 0.38); prop.zPosition = 2
        // Scroller2d API: reusable frame playback instead of custom animation timing.
        prop.run(.manualAnimate(frames: data.propellerFrames(), skScene: self, frameRange: nil,
                               idlePerFrameWait: 0.025, frequency: .foreverAutomatically))
        plane.addChild(prop)
    }
    /// Simulator input overrides leave normal play on the scene input router.
    private var testFlightInput: ((SKSpriteNode2dBase) -> FlightGameplayInput)? {
        #if DEBUG && SKY_PIRATES_AUTOMATION
        guard checks.smokeTest || checks.checkpointTest else { return nil }
        return { [weak self] hero in
            guard let self else { return .init(enabled: false) }
            return .init(direction: self.input(), bounds: self.data.bounds.playableBounds,
                         enabled: hero.health?.isRecovering(at: self.clock.elapsedPlayTime) != true)
        }
        #else
        return nil
        #endif
    }
    #if DEBUG && SKY_PIRATES_AUTOMATION
    func input() -> CGPoint {
        var value = inputState.flightInput(left: .left, right: .right, up: .up, down: .down).direction
        if checks.checkpointTest { return CGPoint(x: 0, y: 1) }
        if checks.smokeTest {
            switch Int(clock.elapsedPlayTime / 2.5) % 4 {
            case 0: value = CGPoint(x: 0, y: 1)
            case 1: value = CGPoint(x: 1, y: 0)
            case 2: value = CGPoint(x: 0, y: -1)
            default: value = CGPoint(x: -1, y: 0)
            }
        }
        return value
    }
    #endif
    private func step() {
        if inputState.consumePress(.restart) {
            _ = restart()
            return
        }
        guard runController.phase != .finished, !checkpointController.hasPendingRespawn, clock.deltaTime > 0 else { return }
        let delta = clock.deltaTime
        #if DEBUG && SKY_PIRATES_AUTOMATION
        if checks.weaponTest, !checks.weaponTestCompleted { verifyIndependentWeapons() }
        #endif
        if rallyHintUntil > 0, clock.elapsedPlayTime >= rallyHintUntil {
            rallyHintUntil = 0
            refreshFlightHint()
        }
        let recovering = player.health?.isRecovering(at: clock.elapsedPlayTime) == true
        #if DEBUG && SKY_PIRATES_AUTOMATION
        let suppressInput = checks.checkpointTest
        #else
        let suppressInput = false
        #endif
        if !recovering, !suppressInput { firePlayerWeapons() }
        for enemy in enemies where enemy.node.parent != nil {
            let offset = CGPoint(x: player.position.x-enemy.node.position.x, y: player.position.y-enemy.node.position.y)
            let distance = hypot(offset.x, offset.y)
            if !enemy.ship {
                let destination = distance < 950 ? FlightMovement.heading(toward: offset) : enemy.node.zRotation + 0.25
                enemy.node.flightMovement?.update(actor: enemy.node, targetHeading: destination, deltaTime: delta)
                if abs(enemy.node.position.x) > 1500 || abs(enemy.node.position.y) > 1500 {
                    enemy.node.zRotation = FlightMovement.heading(toward: CGPoint(x: -enemy.node.position.x, y: -enemy.node.position.y))
                }
            }
            enemy.node.updateObstacleRangedAttack(at: clock.elapsedPlayTime, target: player,
                                                  projectileParent: projectiles, rotation: enemy.node.zRotation)
        }
        #if DEBUG && SKY_PIRATES_AUTOMATION
        if checks.smokeTest { verifyGameplay() }
        if checks.checkpointTest { verifyRallyRespawn() }
        #endif
    }
    func firePlayerWeapons() {
        for (index, action) in weaponActions.enumerated() {
            let trigger = action == .fire ? inputState.isHeld(.fire) : pendingRocketShots.contains(action)
            let fired = player.updateProjectileWeapon(at: index, time: clock.elapsedPlayTime,
                                       triggerHeld: trigger, parent: projectiles, rotation: player.zRotation,
                                       candidates: { [weak self] in self?.enemies.map(\.node) ?? [] })
            #if DEBUG && SKY_PIRATES_AUTOMATION
            checks.shotsFired += fired
            #else
            _ = fired
            #endif
        }
        pendingRocketShots.removeAll(keepingCapacity: true)
    }

    private func finishFrame() {
        guard player != nil else { return }
        #if DEBUG && SKY_PIRATES_AUTOMATION
        checks.cameraTravelled = checks.cameraTravelled.union(CGRect(x: lens.position.x, y: lens.position.y, width: 1, height: 1))
        #endif
        minimapDot.position = data.map.worldToMinimap(player.position)
    }
    private func projectileImpact(_ impact: ProjectileImpact) {
        guard runController.phase != .finished, !checkpointController.hasPendingRespawn else { return }
        if !impact.isSplash, let radius = impact.projectile.projectile?.impact?.splashRadius, radius > 0 {
            let ring = SKShapeNode(circleOfRadius: radius)
            ring.position = world.convert(impact.point, from: self)
            ring.strokeColor = .systemOrange
            ring.lineWidth = 4
            ring.zPosition = 112
            ring.setScale(0.15)
            world.addChild(ring)
            ring.run(.sequence([.group([.scale(to: 1, duration: 0.25), .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
        }
        if impact.target === player {
            #if DEBUG && SKY_PIRATES_AUTOMATION
            checks.hostileImpacts += 1
            #endif
            damagePlayer(source: impact.owner ?? impact.projectile)
        } else if let enemy = enemies.first(where: { $0.node === impact.target }) {
            #if DEBUG && SKY_PIRATES_AUTOMATION
            checks.hits += 1
            #endif
            let source = impact.owner ?? impact.projectile
            if impact.reachedHitLimit != nil { reportActorEvent(.damaged(amount: nil), actor: enemy.node, source: source) }
            if impact.reachedHitLimit == true {
                reportActorEvent(.died, actor: enemy.node, source: source)
                enemy.node.removeFromParent()
                enemies.removeAll { $0.node === enemy.node }
                if objectives.isComplete { finishFlight() }
            }
        }
    }

    func damagePlayer(source: SKNode?) {
        guard runController.phase != .finished, !checkpointController.hasPendingRespawn,
              let hull = player.health,
              player.applyConfiguredDamage(source: source, at: clock.elapsedPlayTime) > 0 else { return }
        #if DEBUG && SKY_PIRATES_AUTOMATION
        checks.contacts += 1
        #endif
        if hull.current == 0 { checkpointController.requestRespawn() }
    }

    private func handleActorEvent(_ event: SceneActorEvent) {
        switch event.kind {
        case .damaged:
            if event.actor === player {
                player.run(.blink(times: 3, duration: 0.8), withKey: "damage")
            }
        case .died:
            explosion(at: event.actor.position)
        @unknown default:
            break
        }
    }
    private func explosion(at position: CGPoint) {
        GameEffects.burst(at: position, in: world, colors: [.systemYellow, .systemOrange], zPosition: 180)
    }

    var flightResults: LevelResultValues {
        LevelResultValues(customFields: ["score": String(statistics.value(for: "score")), "targets": "\(objectives["targets"])/\(totalTargets)"])
    }

    func finishFlight() {
        guard finishLevel(with: .won, values: flightResults, minimumZPosition: hud.zPosition + 1) else { return }
        refreshHUD()
        releaseControls()
        projectiles.removeAllChildren()
        hud.isHidden = levelResultsNode != nil
        if !hud.isHidden { hint.text = "SKIES SECURED  ·  RESTART TO FLY AGAIN" }
    }
    func label(_ text: String, size: CGFloat) -> SKLabelNode {
        GameHUD.label(text, size: size)
    }
    private func makeHUD() {
        var topLeftPanels: [SKNode] = []
        var topRightPanels: [SKNode] = []
        for (position, width) in [(CGPoint(x: -size.width/2+150, y: size.height/2-47), CGFloat(270)),
                                  (CGPoint(x: size.width/2-113, y: size.height/2-37), CGFloat(190))] {
            let panel = SKShapeNode(rectOf: CGSize(width: width, height: 66), cornerRadius: 14)
            panel.fillColor = UIColor(red: 0.025, green: 0.20, blue: 0.27, alpha: 0.72)
            panel.strokeColor = UIColor.white.withAlphaComponent(0.25); panel.zPosition = -1
            panel.position = position; hud.addChild(panel)
            if position.x < 0 { topLeftPanels.append(panel) } else { topRightPanels.append(panel) }
        }
        titleLabel.text = "SKYPIRATES"; titleLabel.fontSize = 25
        titleLabel.horizontalAlignmentMode = .left; titleLabel.position = CGPoint(x: -size.width/2+30, y: size.height/2-44)
        hud.addChild(titleLabel)
        statusLabel.fontSize = 15; statusLabel.horizontalAlignmentMode = .left
        statusLabel.position = CGPoint(x: -size.width/2+30, y: size.height/2-69); hud.addChild(statusLabel)
        scoreLabel.fontSize = 21; scoreLabel.horizontalAlignmentMode = .right
        scoreLabel.position = CGPoint(x: size.width/2-30, y: size.height/2-42); hud.addChild(scoreLabel)
        hint.fontSize = 13; hint.position.y = -size.height/2+30; hud.addChild(hint)
        stick.base.position = CGPoint(x: -size.width/2+96, y: -size.height/2+90)
        stick.base.fillColor = UIColor(red: 0.03, green: 0.22, blue: 0.30, alpha: 0.5)
        stick.base.strokeColor = UIColor.white.withAlphaComponent(0.5); stick.base.lineWidth = 3
        stick.knob.fillColor = UIColor.white.withAlphaComponent(0.65); stick.knob.strokeColor = .clear
        hud.addChild(stick.base)
        fireButton.position = CGPoint(x: size.width/2-86, y: -size.height/2+84)
        fireButton.fillColor = .systemRed; fireButton.strokeColor = UIColor.white.withAlphaComponent(0.7)
        fireButton.lineWidth = 3; fireButton.addChild(label("FIRE", size: 20)); hud.addChild(fireButton)
        for (button, title, color, offset) in [
            (rocketButton, "ROCKET", UIColor.systemBlue, CGFloat(102)),
            (homingButton, "HOMING", UIColor.systemOrange, CGFloat(196))
        ] {
            button.position = CGPoint(x: fireButton.position.x - offset, y: fireButton.position.y)
            button.fillColor = color
            button.strokeColor = UIColor.white.withAlphaComponent(0.7)
            button.lineWidth = 2
            button.addChild(label(title, size: 13))
            hud.addChild(button)
        }
        autoButton.position = CGPoint(x: size.width/2-86, y: -size.height/2+150)
        autoButton.fillColor = UIColor.black.withAlphaComponent(0.3); autoButton.strokeColor = .clear
        autoButton.addChild(label("AUTO ON", size: 12)); hud.addChild(autoButton)
        restartButton.position = CGPoint(x: size.width/2-76, y: size.height/2-75)
        restartButton.fillColor = UIColor.black.withAlphaComponent(0.25); restartButton.strokeColor = .clear
        restartButton.addChild(label("RESTART", size: 12)); hud.addChild(restartButton)
        minimap.position = CGPoint(x: size.width/2-84, y: 25)
        minimap.fillColor = UIColor.black.withAlphaComponent(0.22); minimap.strokeColor = UIColor.white.withAlphaComponent(0.3)
        minimapDot.fillColor = .systemYellow; minimapDot.strokeColor = .clear
        minimap.addChild(minimapDot); hud.addChild(minimap)
        bindHUD(statusLabel) { [weak self] _, _ in
            guard let self else { return "" }
            let rally = self.checkpointController.destination.checkpointID == nil ? "" : "   ·   RALLY"
            return "HULL \(self.player?.health?.current ?? 100)%   ·   TARGETS \(self.objectives["targets"])/\(self.totalTargets)\(rally)"
        }
        bindHUD(scoreLabel) { stats, _ in String(format: "Score %04d", stats.value(for: "score")) }
        func anchor(_ node: SKNode, _ anchor: HUDAnchor) {
            let origin = anchor.position(in: hudBounds)
            layoutHUD(node, at: anchor, offset: CGPoint(x: node.position.x - origin.x, y: node.position.y - origin.y))
        }
        for node in topLeftPanels { layoutHUD(node, at: .topLeft, offset: CGPoint(x: 150, y: -47)) }
        for node in topRightPanels { layoutHUD(node, at: .topRight, offset: CGPoint(x: -113, y: -37)) }
        layoutHUD(titleLabel, at: .topLeft, offset: CGPoint(x: 30, y: -44))
        layoutHUD(statusLabel, at: .topLeft, offset: CGPoint(x: 30, y: -69))
        layoutHUD(scoreLabel, at: .topRight, offset: CGPoint(x: -30, y: -42))
        layoutHUD(restartButton, at: .topRight, offset: CGPoint(x: -76, y: -75))
        anchor(hint, .bottom)
        anchor(stick.base, .bottomLeft)
        for node in [fireButton, rocketButton, homingButton, autoButton] { anchor(node, .bottomRight) }
        anchor(minimap, .right)
    }
    private func refreshHUD() {
        (autoButton.children.first as? SKLabelNode)?.text = playerAutoFire ? "AUTO ON" : "AUTO OFF"
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if levelResultsNode != nil {
            for touch in touches {
                if restart(at: touch.location(in: self)) { break }
            }
            return
        }
        for touch in touches {
            let point = touch.location(in: hud)
            if restartButton.frame.contains(point) { restart(); return }
            if autoButton.frame.contains(point) { toggleAutoFire(); continue }
            if let action = weaponAction(at: point) {
                setInput(action, for: .touch(ObjectIdentifier(touch)))
                continue
            }
            if stick.owner == nil && point.x < 0 {
                steer(touch)
            }
        }
    }
    private func weaponAction(at point: CGPoint) -> Action? {
        if rocketButton.frame.contains(point) { return .rocket }
        if homingButton.frame.contains(point) { return .homingRocket }
        return hypot(point.x - fireButton.position.x, point.y - fireButton.position.y) < 58 ? .fire : nil
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches where ObjectIdentifier(touch) == stick.owner { steer(touch) }
    }
    private func steer(_ touch: UITouch) {
        let id = ObjectIdentifier(touch)
        if stick.update(touch.location(in: stick.base), for: id) {
            inputState.setDirection(stick.direction, for: .touch(id))
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            inputState.setAction(nil, for: .touch(id))
            if stick.release(id) { inputState.setDirection(nil, for: .touch(id)) }
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }
    func key(_ usage: UIKeyboardHIDUsage, pressed: Bool) -> Bool {
        let action: Action
        switch usage {
        case .keyboardSpacebar: action = .fire
        case .keyboard1: action = .rocket
        case .keyboard2: action = .homingRocket
        case .keyboardF: action = .toggleAutoFire
        default: return false
        }
        setInput(pressed ? action : nil, for: .keyboard(Int(usage.rawValue)))
        return true
    }
    private func setInput(_ action: Action?, for source: SceneInputSource) {
        switch inputState.setAction(action, for: source).pressed {
        case .rocket: pendingRocketShots.insert(.rocket)
        case .homingRocket: pendingRocketShots.insert(.homingRocket)
        case .toggleAutoFire: toggleAutoFire()
        default: break
        }
    }
    private func toggleAutoFire() {
        player.projectileWeapons.first?.automaticFire.toggle()
        rallyHintUntil = 0
        refreshFlightHint()
        refreshHUD()
    }
    func releaseControls() {
        inputState.reset()
        pendingRocketShots.removeAll(keepingCapacity: true)
        stick.reset()
    }
    @discardableResult
    func restart(at point: CGPoint? = nil) -> Bool {
        do {
            if runController.phase == .finished {
                guard try replayLevel(at: point, rebuild: { try rebuild() }) else { return false }
            } else {
                try rebuild()
                beginRun(objectiveRules: data.resources.objectiveRules)
            }
            hud.isHidden = false
            return true
        } catch {
            hint.text = error.localizedDescription
            NSLog("SKYPIRATES_RESTART_FAILED %@", error.localizedDescription)
            return false
        }
    }

}
