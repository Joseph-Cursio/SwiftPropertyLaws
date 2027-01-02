import Dispatch

/// Wait for a Dispatch callback, which takes the calling task out of its run
/// for that long.
func pauseOutside(milliseconds: Int = 10) async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        outsideQueue.asyncAfter(deadline: .now() + .milliseconds(milliseconds)) {
            continuation.resume()
        }
    }
}
