/// Whether this compiler and this system have `Task.immediate`.
var hasImmediateTasks: Bool {
    #if compiler(>=6.2)
    if #available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *) { return true }
    #endif
    return false
}

/// Start `work` in a task that runs at once, on the calling thread, until it
/// first suspends, so that the enqueue hook doesn't see it start. Does nothing
/// without ``hasImmediateTasks``.
func startImmediately(_ work: @escaping @Sendable () async -> Void) {
    #if compiler(>=6.2)
    if #available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *) {
        Task.immediate {
            await work()
        }
    }
    #endif
}
