import Foundation

struct DetectionConfiguration: Sendable {
    static let motorcyclePrototype = DetectionConfiguration()

    let version = "motorcycle-rule-v0.1"
    let calibrationDuration: TimeInterval = 3
    let smoothingAlpha = 0.35
    let minimumAccelerationThreshold = 6.5
    let minimumJerkThreshold = 55.0
    let accelerationNoiseMultiplier = 5.0
    let jerkNoiseMultiplier = 5.0
    let refractoryPeriod: TimeInterval = 0.65
    let minimumMovingSpeed = 1.5
    let maximumLocationAge: TimeInterval = 5
}

struct ImpactDetector: Sendable {
    private let configuration: DetectionConfiguration
    private var previousElapsedTime: TimeInterval?
    private var previousFilteredAcceleration = 0.0
    private var accelerationNoise = ExponentialNoiseEstimate()
    private var jerkNoise = ExponentialNoiseEstimate()
    private var lastEventTime = -Double.infinity

    init(configuration: DetectionConfiguration = .motorcyclePrototype) {
        self.configuration = configuration
    }

    mutating func process(
        sample: MotionSample,
        nearestLocation: LocationSample?
    ) -> ImpactEvent? {
        guard let previousElapsedTime else {
            self.previousElapsedTime = sample.elapsedTime
            self.previousFilteredAcceleration = sample.verticalAcceleration
            return nil
        }

        let deltaTime = sample.elapsedTime - previousElapsedTime
        self.previousElapsedTime = sample.elapsedTime

        guard deltaTime > 0.002, deltaTime < 0.1 else {
            previousFilteredAcceleration = sample.verticalAcceleration
            return nil
        }

        let filteredAcceleration =
            configuration.smoothingAlpha * sample.verticalAcceleration
            + (1 - configuration.smoothingAlpha) * previousFilteredAcceleration
        let verticalJerk = (filteredAcceleration - previousFilteredAcceleration) / deltaTime
        previousFilteredAcceleration = filteredAcceleration

        let accelerationMagnitude = abs(filteredAcceleration)
        let jerkMagnitude = abs(verticalJerk)

        let accelerationThreshold = max(
            configuration.minimumAccelerationThreshold,
            accelerationNoise.mean
                + configuration.accelerationNoiseMultiplier * accelerationNoise.standardDeviation
        )
        let jerkThreshold = max(
            configuration.minimumJerkThreshold,
            jerkNoise.mean + configuration.jerkNoiseMultiplier * jerkNoise.standardDeviation
        )

        let isCalibrating = sample.elapsedTime < configuration.calibrationDuration
        let isInsideRefractoryWindow =
            sample.elapsedTime - lastEventTime < configuration.refractoryPeriod
        let isKnownToBeStationary = nearestLocation.flatMap(\.speedMetersPerSecond)
            .map { $0 < configuration.minimumMovingSpeed } ?? false

        let isCandidate =
            !isCalibrating
            && !isInsideRefractoryWindow
            && !isKnownToBeStationary
            && accelerationMagnitude >= accelerationThreshold
            && jerkMagnitude >= jerkThreshold

        if !isCandidate {
            let isLikelyBaseline =
                accelerationMagnitude < accelerationThreshold
                && jerkMagnitude < jerkThreshold
            if isLikelyBaseline || isCalibrating {
                accelerationNoise.add(accelerationMagnitude)
                jerkNoise.add(jerkMagnitude)
            }
            return nil
        }

        lastEventTime = sample.elapsedTime

        let accelerationRatio = accelerationMagnitude / accelerationThreshold
        let jerkRatio = jerkMagnitude / jerkThreshold
        let rawScore = 25 * accelerationRatio + 20 * jerkRatio
        let score = min(100, max(1, Int(rawScore.rounded())))
        let severity: ImpactSeverity = switch score {
        case ..<55: .minor
        case ..<78: .major
        default: .catastrophic
        }

        let usableLocation: LocationSample?
        if let nearestLocation,
           abs(sample.elapsedTime - nearestLocation.elapsedTime)
            <= configuration.maximumLocationAge {
            usableLocation = nearestLocation
        } else {
            usableLocation = nil
        }

        return ImpactEvent(
            id: UUID(),
            elapsedTime: sample.elapsedTime,
            severity: severity,
            impactScore: score,
            verticalAcceleration: filteredAcceleration,
            verticalJerk: verticalJerk,
            latitude: usableLocation?.latitude,
            longitude: usableLocation?.longitude,
            speedMetersPerSecond: usableLocation?.speedMetersPerSecond,
            detectorVersion: configuration.version
        )
    }
}

private struct ExponentialNoiseEstimate: Sendable {
    private(set) var mean = 0.0
    private(set) var variance = 1.0
    private var hasValue = false
    private let alpha = 0.015

    var standardDeviation: Double {
        sqrt(max(variance, 0.01))
    }

    mutating func add(_ value: Double) {
        guard hasValue else {
            mean = value
            variance = 1
            hasValue = true
            return
        }

        let difference = value - mean
        mean += alpha * difference
        variance = (1 - alpha) * (variance + alpha * difference * difference)
    }
}
