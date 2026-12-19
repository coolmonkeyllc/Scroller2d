// Copyright (c) 2026 Cool Monkey LLC
// SPDX-License-Identifier: MIT
// Demo Swift source only; see ../LICENSE.

// Development-only scene verification. Enable SKY_PIRATES_AUTOMATION in Swift compilation conditions.
#if DEBUG && SKY_PIRATES_AUTOMATION
import SpriteKit
import UIKit
import Scroller2d

@MainActor final class SkyPiratesVerificationState {
    let smokeTest = ProcessInfo.processInfo.arguments.contains("--verify-gameplay")
    let checkpointTest = ProcessInfo.processInfo.arguments.contains("--verify-checkpoint-respawn")
    let weaponTest = ProcessInfo.processInfo.arguments.contains("--verify-weapons")
    var checkpointTestStage = 0
    var weaponTestCompleted = false
    var smokeReported = false
    var smokeSequenceComplete = false
    var cameraTravelled = CGRect.zero
    var travelled = CGRect.zero
    var shotsFired = 0
    var hits = 0
    var contacts = 0
    var hostileImpacts = 0
}

extension GameScene {
    func verifyIndependentWeapons() {
        checks.weaponTestCompleted = true
        let bullets = player.projectileWeapons[0]
        bullets.automaticFire = false
        let inputs: [(UIKeyboardHIDUsage, String, Int)] = [
            (.keyboardSpacebar, "pilot_round", 2),
            (.keyboard1, "pilot_rocket", 1),
            (.keyboard2, "pilot_homing_rocket", 1)
        ]
        for (input, image, count) in inputs {
            projectiles.removeAllChildren()
            _ = key(input, pressed: true)
            firePlayerWeapons()
            _ = key(input, pressed: false)
            let images = projectiles.children.compactMap { ($0 as? SKSpriteNodeSharedBase)?.projectile?.image }
            precondition(images == Array(repeating: image, count: count), "Unexpected volley: \(images)")
            firePlayerWeapons()
            precondition(projectiles.children.count == count)
        }
        bullets.reset()
        NSLog("SKYPIRATES_INDEPENDENT_WEAPONS_PASSED bullets=2 blueRocket=1 orangeRocket=1")
    }

    func verifyRallyRespawn() {
        if checks.checkpointTestStage == 0, clock.elapsedPlayTime > 0.3 {
            checks.checkpointTestStage = 1
        } else if checks.checkpointTestStage == 2, checkpointController.destination.checkpointID != nil {
            checks.checkpointTestStage = 3
            // Exercise the normal damage path with a non-cardinal heading.
            player.zRotation = 0.6
        } else {
            return
        }
        player.health?.restore(20, at: clock.elapsedPlayTime)
        damagePlayer(source: nil)
    }
    func verifyGameplay() {
        checks.travelled = checks.travelled.union(CGRect(x: player.position.x, y: player.position.y, width: 1, height: 1))
        guard clock.elapsedPlayTime > 10, !checks.smokeReported, !checks.smokeSequenceComplete else { return }
        checks.smokeReported = true
        let passed = checks.travelled.width > 200 && checks.travelled.height > 200 && checks.shotsFired > 20 && checks.hits > 0
            && checks.contacts > 0 && checks.hostileImpacts > 0 && checks.cameraTravelled.width > 200 && checks.cameraTravelled.height > 200
            && lens.position.x.isFinite && lens.position.y.isFinite
        NSLog("SKYPIRATES_SMOKE_%@ xRange=%.0f yRange=%.0f shots=%d hits=%d hostileImpacts=%d contacts=%d cameraX=%.0f cameraY=%.0f",
              passed ? "PASSED" : "FAILED", checks.travelled.width, checks.travelled.height, checks.shotsFired, checks.hits, checks.hostileImpacts, checks.contacts, lens.position.x, lens.position.y)
        guard passed else { return }
        checks.smokeSequenceComplete = true
        // Explicitly exercise result presentation and the same restart path used by touch/R.
        finishFlight()
        guard runController.phase == .finished, let screen = levelResultsNode, let button = screen.childNode(withName: "//replay") else {
            preconditionFailure("Missing configured Skypirates results")
        }
        let title = (screen.childNode(withName: "//title")?.children.first as? SKLabelNode)?.text
        precondition(title == "SKIES SECURED")
        let values = flightResults.customFields
        for (key, value) in values {
            let label = screen.childNode(withName: "//result.\(key)")?.childNode(withName: "value") as? SKLabelNode
            precondition(label?.text == value)
        }
        let hit = convert(CGPoint.zero, from: button)
        precondition(!restart(at: CGPoint(x: hit.x + 1000, y: hit.y)))
        let restarted = restart(at: hit)
        let replayed = restarted && runController.phase != .finished && player.health?.current == 100 && statistics.value(for: "score") == 0 && objectives["targets"] == 0
            && enemies.count == totalTargets && projectiles.children.isEmpty && levelResultsNode == nil
            && !hud.isHidden && hud.parent === lens && titleLabel.parent === hud
            && clock.elapsedPlayTime == 0 && checkpointController.reachedCheckpointIDs.isEmpty
        setSceneActive(false)
        let paused = isPaused && stick.owner == nil && !inputState.isHeld(.fire)
        setSceneActive(true)
        let resumed = !isPaused && clock.deltaTime == 0 && runController.phase == .playing
        NSLog("SKYPIRATES_REPLAY_%@ pauseResume=%@ targets=%d", replayed ? "PASSED" : "FAILED",
              paused && resumed ? "passed" : "failed", enemies.count)
    }
}
#endif
