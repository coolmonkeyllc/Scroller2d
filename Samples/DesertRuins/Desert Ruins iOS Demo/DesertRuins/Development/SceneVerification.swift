// Development-only scene verification. Enable DESERT_RUINS_AUTOMATION in Swift compilation conditions.
#if DEBUG && DESERT_RUINS_AUTOMATION
import SpriteKit
import UIKit
import Scroller2d

@MainActor final class DesertRuinsVerificationState {
    let routeTest = ProcessInfo.processInfo.arguments.contains("--verify-scene-route")
    var routeStage = 0
    var routeCoins = 0
    var routeTime: TimeInterval = 0
    var routeBeacon: UUID?
    let smokeTest = ProcessInfo.processInfo.arguments.contains("--verify-gameplay")
    var testStage = 0
    var testStart: TimeInterval?
    var testDirection: CGFloat = 0
    var testClimb: CGFloat = 0
    var testGripStart: CGFloat = 0
    var testRopeJumps = 0
    var testPreviousX: CGFloat = 0
    var testBridgeJumped = false
}

extension GameScene {
    func verifyRouteSetup() {
        if checks.routeStage == 0, clock.elapsedPlayTime > 0.2 {
            // Put the hero close to authored objects and let SpriteKit report contact.
            player.position = CGPoint(x: -25, y: -98)
            checks.routeStage = 1
        } else if checks.routeStage == 1, statistics.collectedCoins > 0 {
            player.position = CGPoint(x: 90, y: -107)
            checks.routeStage = 2
        } else if checks.routeStage == 2, let lastBeaconID = levelCheckpointDestination?.checkpointID {
            checks.routeBeacon = lastBeaconID
            checks.routeCoins = statistics.collectedCoins
            checks.routeTime = clock.elapsedPlayTime
            player.position = CGPoint(x: 225, y: -151)
            player.physicsBody?.velocity = .zero
            checks.routeStage = 3
        } else if checks.routeStage == 4, clock.elapsedPlayTime > checks.routeTime + 0.25 {
            player.position = CGPoint(x: -100, y: -106)
            checks.routeStage = 5
        } else if checks.routeStage == 5, statistics.collectedCoins > checks.routeCoins {
            player.position = CGPoint(x: 82, y: -106)
            checks.routeStage = 6
        }
    }

    func verifyArrival(_ index: Int) {
        precondition(clock.elapsedPlayTime > checks.routeTime)
        precondition(levelCheckpointDestination?.checkpointID == checks.routeBeacon)
        if index == 1, checks.routeStage == 3 {
            precondition(statistics.collectedCoins == checks.routeCoins && player.position == CGPoint(x: -239, y: -64))
            checks.routeTime = clock.elapsedPlayTime
            checks.routeStage = 4
            NSLog("DESERTRUINS_DROP_PASSED coins=%d time=%.2f", statistics.collectedCoins, clock.elapsedPlayTime)
        } else if index == 0, checks.routeStage == 6 {
            precondition(statistics.collectedCoins == checks.routeCoins + 1 && player.position == CGPoint(x: 292, y: -105))
            let checkpoint = checkpointController.destination
            precondition(checkpoint.checkpointID == checks.routeBeacon)
            precondition(checkpointController.reachedCheckpointIDs.contains(checkpoint.checkpointID!))
            precondition(levelPickups.contains { $0.kind == .coin && $0.node.parent == nil })
            checks.routeStage = 7
            NSLog("DESERTRUINS_RETURN_PASSED coins=%d time=%.2f checkpoint=preserved", statistics.collectedCoins, clock.elapsedPlayTime)
        }
    }

    // Runs the course using the same movement, jump, collision, and slash code as touch input.
    /// Advances the automated gameplay smoke test and logs completion or timeout.
    func verifyGameplay(at time: TimeInterval) {
        if checks.testStart == nil { checks.testStart = time }
        let movingRight = player.position.x > checks.testPreviousX
        defer { checks.testPreviousX = player.position.x }
        guard checks.testStage < 15, time-(checks.testStart ?? time) < 28 else {
            if checks.testStage < 15 {
                NSLog("DESERTRUINS_SMOKE_FAILED stage=%d x=%.1f y=%.1f deaths=%d ropeJumps=%d",
                      checks.testStage, player.position.x, player.position.y, statistics.respawnCount, checks.testRopeJumps)
                checks.testStage = 15
                checks.testDirection = 0
                checks.testClimb = 0
            }
            return
        }
        switch checks.testStage {
        case 0:
            checks.testDirection = 1
            if player.position.x >= -145, player.isGrounded { jump(); checks.testStage = 1 }
        case 1:
            if checkpointController.reachedCheckpointIDs.count == 1 { checks.testStage = 2 }
        case 2:
            if player.position.x > 172 { checks.testDirection = 0 }
            if statistics.respawnCount == 1 && abs(player.position.x-checkpointController.destination.position.x) < 24 { checks.testStage = 3 }
        case 3:
            checks.testDirection = 1
            if player.position.x >= 111, player.isGrounded { jump(); checks.testStage = 4 }
        case 4:
            if player.position.x >= 423, player.isGrounded { jump(); checks.testStage = 5 }
        case 5:
            if player.position.x >= 595 { slash(); checks.testStage = 6 }
        case 6:
            if guardian == nil, player.position.x >= 688, player.isGrounded { jump(); checks.testStage = 7 }
        case 7:
            if statistics.respawnCount == 2, checkpointController.reachedCheckpointIDs.count == 2,
               player.position.x >= 985, player.isGrounded { jump(); checks.testStage = 8 }
        case 8:
            if let distance = testGripDistance(on: 0) {
                checks.testGripStart = distance
                checks.testClimb = -1
                checks.testStage = 9
            }
        case 9:
            if let distance = testGripDistance(on: 0), distance < checks.testGripStart - 12 {
                checks.testClimb = 1
                checks.testStage = 10
            }
        case 10:
            if let distance = testGripDistance(on: 0), distance >= checks.testGripStart - 1 {
                checks.testClimb = 0
                if player.position.x >= 1195, movingRight { jump(); checks.testStage = 11 }
            }
        case 11:
            if checks.testRopeJumps == 1, let distance = testGripDistance(on: 1) {
                checks.testGripStart = distance
                checks.testClimb = distance >= 20 ? -1 : 1
                checks.testStage = 12
            }
        case 12:
            if let distance = testGripDistance(on: 1), abs(distance - checks.testGripStart) >= 14 {
                checks.testClimb = 0
                if player.position.x >= 1405, movingRight { jump(); checks.testStage = 13 }
            }
        case 13:
            if player.position.x >= 1860, player.groundSupport?.kind == .bridge { jump(); checks.testStage = 14 }
        case 14:
            if won, statistics.respawnCount == 2, checkpointController.reachedCheckpointIDs.count == 2, checks.testRopeJumps == 2, checks.testBridgeJumped,
               let results = levelResultsNode, let result = levelRunResult, statistics.collectedArtifacts == 1 {
                precondition(statistics.collectedCoins == levelPickups.filter { $0.kind == .coin && $0.node.parent == nil }.count)
                NSLog("DESERTRUINS_SMOKE_PASSED checkpoints=2 deaths=%d coins=%d ropeJumps=%d bridgeJump=verified guardian=defeated relic=recovered levelEnd=shown replay=available",
                      statistics.respawnCount, statistics.collectedCoins, checks.testRopeJumps)
                checks.testStage = 15
                checks.testDirection = 0
                let expectedTitle = data.level.levelEnd?.windowItems?.first { $0.type == "title" }?.text
                precondition((results.childNode(withName: "//title")?.children.first as? SKLabelNode)?.text == expectedTitle)
                precondition(result.values == LevelResultValues(coinsCollected: statistics.collectedCoins, coinTotal: statistics.totalCoins, artifactsCollected: 1))
                precondition(result.elapsedPlayTime > 0)
                let seconds = Int(result.elapsedPlayTime)
                let shownTime = (results.childNode(withName: "//timeCount")?.childNode(withName: "value") as? SKLabelNode)?.text
                precondition(shownTime == String(format: "%d:%02d", seconds / 60, seconds % 60))
                precondition((results.childNode(withName: "//coinCount")?.childNode(withName: "value") as? SKLabelNode)?.text == "\(statistics.collectedCoins)/\(statistics.totalCoins)")
                guard let button = results.childNode(withName: "//replay") else { preconditionFailure("Missing Replay") }
                let point = convert(CGPoint.zero, from: button)
                precondition(!replay(at: CGPoint(x: point.x + 1000, y: point.y)))
                precondition(replay(at: point))
                precondition(clock.elapsedPlayTime == 0 && levelResultsNode == nil && levelRunResult == nil)
                precondition(checkpointController.reachedCheckpointIDs.isEmpty && guardian != nil)
                precondition(statistics.collectedCoins == 0 && statistics.collectedArtifacts == 0 && !won)
                precondition(statistics.totalCoins > 0 && levelPickups.allSatisfy { $0.node.parent != nil })
                NSLog("DESERTRUINS_LEVEL_REPLAY_PASSED coins=%d clock=reset beacons=reset guardian=restored", statistics.totalCoins)
            }
        default: break
        }
    }

    /// Measures the hero's current grip along the expected rope in the simulator check.
    func testGripDistance(on index: Int) -> CGFloat? {
        guard climber?.isAttached == true, climbableSpans.indices.contains(index) else { return nil }
        let span = climbableSpans[index]
        let position = player.convert(CGPoint.zero, to: self)
        let hand = CGPoint(x: position.x + gripOffset.dx, y: position.y + gripOffset.dy)
        if index == 0, let top = span.point(at: 0, in: self),
           let bottom = span.point(at: span.length, in: self) {
            let dx = bottom.x - top.x, dy = bottom.y - top.y
            let length = hypot(dx, dy)
            guard length > 0 else { return nil }
            let distance = ((hand.x - top.x) * dx + (hand.y - top.y) * dy) / length
            let error = abs((hand.x - top.x) * dy - (hand.y - top.y) * dx) / length
            return error < 2 && distance >= -2 && distance <= length + 2 ? distance : nil
        }
        let step: CGFloat = 4
        var nearest: CGFloat?
        var closest: CGFloat = 2.1
        // Sample along the span rather than projecting across its endpoints,
        // so the test also works while the second rope bends between links.
        for distance in stride(from: 0, through: span.length, by: step) {
            guard let point = span.point(at: distance, in: self) else { return nil }
            let separation = hypot(hand.x - point.x, hand.y - point.y)
            if separation < closest {
                nearest = distance
                closest = separation
            }
        }
        return nearest
    }
 }

#endif
