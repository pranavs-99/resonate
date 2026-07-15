import Foundation

/// The abstraction the whole interaction loop is built behind.
/// The loop must be testable on-wrist with `SimulatedHRVSource` before the
/// HealthKit pipeline is trusted. Do not couple anything downstream to
/// HealthKit types.
protocol HRVSource: AnyObject {
    var samples: AsyncStream<HRVSample> { get }
    func start() async throws
    func stop()
}
