import CoreMotion
import Foundation

enum MotionRecorderError: LocalizedError {
    case unavailable
    case alreadyRecording

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "Device Motion is unavailable on this iPhone."
        case .alreadyRecording:
            "A motion recording is already active."
        }
    }
}

final class MotionRecorder {
    private let manager = CMMotionManager()
    private let operationQueue: OperationQueue
    private(set) var isRecording = false

    init(callbackQueue: DispatchQueue) {
        let operationQueue = OperationQueue()
        operationQueue.name = "in.deargormint.motion"
        operationQueue.maxConcurrentOperationCount = 1
        operationQueue.qualityOfService = .userInitiated
        operationQueue.underlyingQueue = callbackQueue
        self.operationQueue = operationQueue
    }

    var isAvailable: Bool {
        manager.isDeviceMotionAvailable
    }

    func start(
        startedAtUptime: TimeInterval,
        onSample: @escaping (MotionSample) -> Void
    ) throws {
        guard manager.isDeviceMotionAvailable else {
            throw MotionRecorderError.unavailable
        }
        guard !isRecording else {
            throw MotionRecorderError.alreadyRecording
        }

        manager.deviceMotionUpdateInterval = 1.0 / 100.0
        let availableFrames = CMMotionManager.availableAttitudeReferenceFrames()
        let frame: CMAttitudeReferenceFrame = availableFrames.contains(.xArbitraryCorrectedZVertical)
            ? .xArbitraryCorrectedZVertical
            : .xArbitraryZVertical

        manager.startDeviceMotionUpdates(using: frame, to: operationQueue) { motion, _ in
            guard let motion else { return }

            let user = motion.userAcceleration
            let gravity = motion.gravity
            let rotation = motion.rotationRate
            let verticalAcceleration = (
                user.x * gravity.x
                    + user.y * gravity.y
                    + user.z * gravity.z
            ) * 9.80665

            onSample(
                MotionSample(
                    elapsedTime: max(0, motion.timestamp - startedAtUptime),
                    userAccelerationX: user.x,
                    userAccelerationY: user.y,
                    userAccelerationZ: user.z,
                    gravityX: gravity.x,
                    gravityY: gravity.y,
                    gravityZ: gravity.z,
                    rotationX: rotation.x,
                    rotationY: rotation.y,
                    rotationZ: rotation.z,
                    pitch: motion.attitude.pitch,
                    roll: motion.attitude.roll,
                    yaw: motion.attitude.yaw,
                    verticalAcceleration: verticalAcceleration
                )
            )
        }

        isRecording = true
    }

    func stop() {
        guard isRecording else { return }
        manager.stopDeviceMotionUpdates()
        isRecording = false
    }
}
