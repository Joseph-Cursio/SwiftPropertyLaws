import Foundation // swiftlint:disable:this unused_import - brings pthread on every platform

extension VirtualTimeScheduler {
    /// The scheduler that owns the calling thread, if any. Read by the
    /// enqueue hook on every global enqueue in the process.
    static var current: VirtualTimeScheduler? {
        get {
            pthread_getspecific(threadKey).map {
                Unmanaged<VirtualTimeScheduler>.fromOpaque($0).takeUnretainedValue()
            }
        }
        set {
            pthread_setspecific(threadKey, newValue.map { Unmanaged.passUnretained($0).toOpaque() })
        }
    }

    /// Whether the task running on this thread, the run's, is known by its token
    /// to be one of this run's.
    var isRunningItsOwnTask: Bool { RunMembership.token?.run === self }

    private static let threadKey: pthread_key_t = {
        var key = pthread_key_t()
        pthread_key_create(&key, nil)
        return key
    }()
}
