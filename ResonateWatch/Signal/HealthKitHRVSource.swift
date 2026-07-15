import Foundation
import HealthKit

/// The real signal. Built SECOND, behind the same protocol as the simulator.
///
/// Verified constraints this implementation is designed around:
/// - HealthKit exposes SDNN, not RMSSD. RMSSD is derived here from
///   beat-to-beat intervals via `HKHeartbeatSeriesSample`.
/// - There is no continuous on-demand real-time HRV; samples arrive on
///   Apple's schedule, observed with `HKAnchoredObjectQuery`.
/// - Frequent heart-rate sampling requires a background `HKWorkoutSession`,
///   started for the duration of the focus block.
/// - Raw PPG is not accessible. ECG is not passive. Neither is used.
///
/// FIRST ENGINEERING TASK on this source: measure real arrival cadence.
/// Every delivery timestamp is reported via `onSampleArrival` so the session
/// log can answer "do samples arrive often enough to feed a rolling window?"
/// BEFORE any threshold is tuned.
final class HealthKitHRVSource: NSObject, HRVSource {

    private let healthStore = HKHealthStore()
    private let motionGate: MotionGate

    private var workoutSession: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var anchoredQuery: HKAnchoredObjectQuery?
    private var anchor: HKQueryAnchor?

    // Stream created eagerly so no sample is dropped before consumption.
    let samples: AsyncStream<HRVSample>
    private let continuation: AsyncStream<HRVSample>.Continuation

    /// Cadence instrumentation hook — called on EVERY heartbeat-series
    /// delivery, before any processing. Wire this to the session log.
    var onSampleArrival: ((Date) -> Void)?

    init(motionGate: MotionGate) {
        self.motionGate = motionGate
        (samples, continuation) = AsyncStream.makeStream(of: HRVSample.self)
        super.init()
    }

    // MARK: HRVSource

    func start() async throws {
        try await requestAuthorization()
        motionGate.start()
        try startWorkoutSession()
        startObservingHeartbeatSeries()
    }

    func stop() {
        if let anchoredQuery { healthStore.stop(anchoredQuery) }
        anchoredQuery = nil
        workoutSession?.end()
        builder?.endCollection(withEnd: Date()) { _, _ in }
        motionGate.stop()
        continuation.finish()
    }

    // MARK: Authorization

    private func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HRVSourceError.healthDataUnavailable
        }
        let read: Set<HKObjectType> = [
            HKSeriesType.heartbeat(),
            HKQuantityType(.heartRate),
        ]
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        try await healthStore.requestAuthorization(toShare: share, read: read)
    }

    // MARK: Workout session (keeps sampling frequent in background)

    private func startWorkoutSession() throws {
        let config = HKWorkoutConfiguration()
        config.activityType = .mindAndBody
        config.locationType = .indoor

        let session = try HKWorkoutSession(healthStore: healthStore, configuration: config)
        let builder = session.associatedWorkoutBuilder()
        builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore,
                                                     workoutConfiguration: config)
        session.startActivity(with: Date())
        builder.beginCollection(withStart: Date()) { _, _ in }

        self.workoutSession = session
        self.builder = builder
    }

    // MARK: Heartbeat series observation

    private func startObservingHeartbeatSeries() {
        let type = HKSeriesType.heartbeat()
        let handler: (HKAnchoredObjectQuery, [HKSample]?, [HKDeletedObject]?,
                      HKQueryAnchor?, Error?) -> Void = { [weak self] _, samples, _, newAnchor, _ in
            guard let self else { return }
            self.anchor = newAnchor
            let arrivedAt = Date()
            for sample in samples ?? [] {
                self.onSampleArrival?(arrivedAt)
                if let series = sample as? HKHeartbeatSeriesSample {
                    self.process(series)
                }
            }
        }

        let query = HKAnchoredObjectQuery(
            type: type,
            predicate: HKQuery.predicateForSamples(withStart: Date(), end: nil),
            anchor: anchor,
            limit: HKObjectQueryNoLimit,
            resultsHandler: handler
        )
        query.updateHandler = handler
        healthStore.execute(query)
        anchoredQuery = query
    }

    /// Enumerate beat-to-beat intervals and derive RMSSD.
    private func process(_ series: HKHeartbeatSeriesSample) {
        var beatOffsets: [(offset: TimeInterval, precededByGap: Bool)] = []

        let query = HKHeartbeatSeriesQuery(heartbeatSeries: series) {
            [weak self] _, offset, precededByGap, done, error in
            guard let self, error == nil else { return }
            beatOffsets.append((offset, precededByGap))
            if done {
                self.emitSample(from: series, beats: beatOffsets)
            }
        }
        healthStore.execute(query)
    }

    private func emitSample(from series: HKHeartbeatSeriesSample,
                            beats: [(offset: TimeInterval, precededByGap: Bool)]) {
        // Successive inter-beat-interval differences; a gap breaks succession.
        var squaredDiffs: [Double] = []
        var previousIBI: Double?
        for i in 1..<max(beats.count, 1) {
            if beats[i].precededByGap {
                previousIBI = nil
                continue
            }
            let ibi = (beats[i].offset - beats[i - 1].offset) * 1000.0 // ms
            if let prev = previousIBI {
                let d = ibi - prev
                squaredDiffs.append(d * d)
            }
            previousIBI = ibi
        }
        // Too few intervals ⇒ unreliable RMSSD ⇒ emit nothing. Stay silent.
        guard squaredDiffs.count >= 5 else { return }
        let rmssd = sqrt(squaredDiffs.reduce(0, +) / Double(squaredDiffs.count))

        let gatePassed = motionGate.windowPassed(from: series.startDate,
                                                 to: series.endDate)
        continuation.yield(HRVSample(
            timestamp: series.endDate,
            rmssd: rmssd,
            motionGatePassed: gatePassed,
            source: .healthKit
        ))
    }
}

enum HRVSourceError: Error {
    case healthDataUnavailable
}
