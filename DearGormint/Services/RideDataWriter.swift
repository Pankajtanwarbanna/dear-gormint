import Foundation

enum RideFileSystem {
    static func rootDirectory() throws -> URL {
        let applicationSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let root = applicationSupport.appendingPathComponent("Khadda", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true
        )
        return root
    }

    static func fileURL(forRelativePath relativePath: String) throws -> URL {
        try rootDirectory().appendingPathComponent(relativePath)
    }
}

final class RideDataWriter {
    let motionCSVRelativePath: String
    let locationCSVRelativePath: String

    private let motionHandle: FileHandle
    private let locationHandle: FileHandle
    private var motionBuffer = ""
    private var locationBuffer = ""
    private var isFinished = false
    private let flushThreshold = 64 * 1_024

    init(rideID: UUID) throws {
        let relativeDirectory = "Rides/\(rideID.uuidString)"
        let root = try RideFileSystem.rootDirectory()
        let rideDirectory = root.appendingPathComponent(relativeDirectory, isDirectory: true)
        try FileManager.default.createDirectory(
            at: rideDirectory,
            withIntermediateDirectories: true
        )

        motionCSVRelativePath = "\(relativeDirectory)/motion.csv"
        locationCSVRelativePath = "\(relativeDirectory)/location.csv"

        let motionURL = rideDirectory.appendingPathComponent("motion.csv")
        let locationURL = rideDirectory.appendingPathComponent("location.csv")
        FileManager.default.createFile(atPath: motionURL.path, contents: nil)
        FileManager.default.createFile(atPath: locationURL.path, contents: nil)

        motionHandle = try FileHandle(forWritingTo: motionURL)
        locationHandle = try FileHandle(forWritingTo: locationURL)

        try motionHandle.write(contentsOf: Data(MotionCSV.header.utf8))
        try locationHandle.write(contentsOf: Data(LocationCSV.header.utf8))
    }

    deinit {
        try? finish()
    }

    func append(_ sample: MotionSample) throws {
        guard !isFinished else { return }
        motionBuffer += MotionCSV.row(sample)
        if motionBuffer.utf8.count >= flushThreshold {
            try flushMotion()
        }
    }

    func append(_ sample: LocationSample) throws {
        guard !isFinished else { return }
        locationBuffer += LocationCSV.row(sample)
        if locationBuffer.utf8.count >= flushThreshold {
            try flushLocation()
        }
    }

    func finish() throws {
        guard !isFinished else { return }
        try flushMotion()
        try flushLocation()
        try motionHandle.synchronize()
        try locationHandle.synchronize()
        try motionHandle.close()
        try locationHandle.close()
        isFinished = true
    }

    private func flushMotion() throws {
        guard !motionBuffer.isEmpty else { return }
        try motionHandle.write(contentsOf: Data(motionBuffer.utf8))
        motionBuffer.removeAll(keepingCapacity: true)
    }

    private func flushLocation() throws {
        guard !locationBuffer.isEmpty else { return }
        try locationHandle.write(contentsOf: Data(locationBuffer.utf8))
        locationBuffer.removeAll(keepingCapacity: true)
    }
}

private enum MotionCSV {
    static let header = [
        "elapsed_s",
        "user_accel_x_g", "user_accel_y_g", "user_accel_z_g",
        "gravity_x_g", "gravity_y_g", "gravity_z_g",
        "rotation_x_rad_s", "rotation_y_rad_s", "rotation_z_rad_s",
        "pitch_rad", "roll_rad", "yaw_rad", "vertical_accel_m_s2"
    ].joined(separator: ",") + "\n"

    static func row(_ sample: MotionSample) -> String {
        [
            sample.elapsedTime,
            sample.userAccelerationX, sample.userAccelerationY, sample.userAccelerationZ,
            sample.gravityX, sample.gravityY, sample.gravityZ,
            sample.rotationX, sample.rotationY, sample.rotationZ,
            sample.pitch, sample.roll, sample.yaw, sample.verticalAcceleration
        ].map(CSVNumber.string).joined(separator: ",") + "\n"
    }
}

private enum LocationCSV {
    static let header = [
        "elapsed_s", "latitude", "longitude", "altitude_m",
        "horizontal_accuracy_m", "speed_m_s", "course_degrees"
    ].joined(separator: ",") + "\n"

    static func row(_ sample: LocationSample) -> String {
        [
            CSVNumber.string(sample.elapsedTime),
            CSVNumber.string(sample.latitude),
            CSVNumber.string(sample.longitude),
            CSVNumber.string(sample.altitude),
            CSVNumber.string(sample.horizontalAccuracy),
            sample.speedMetersPerSecond.map(CSVNumber.string) ?? "",
            sample.course.map(CSVNumber.string) ?? ""
        ].joined(separator: ",") + "\n"
    }
}

private enum CSVNumber {
    static func string(_ value: Double) -> String {
        String(
            format: "%.8f",
            locale: Locale(identifier: "en_US_POSIX"),
            arguments: [value]
        )
    }
}
