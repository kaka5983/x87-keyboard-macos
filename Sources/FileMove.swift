import AppKit

// A generation is eligible only after Finder changed the pasteboard during
// this cut. Never let a future paste turn an unconfirmed copy into a move.
final class FileMove {
    private let board: NSPasteboard
    private let foreground: () -> pid_t?
    private var pending: (pid: pid_t, before: Int, limit: TimeInterval)?
    private var confirmed: (pid: pid_t, count: Int)?
    private var timer: Timer?

    init(board: NSPasteboard = .general,
         foreground: @escaping () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }) {
        self.board = board
        self.foreground = foreground
    }

    func clear() {
        cancelPending()
        confirmed = nil
    }

    func cancelPending() {
        timer?.invalidate()
        timer = nil
        pending = nil
    }

    func begin(_ pid: pid_t, selected: Bool) {
        clear()
        guard selected else { return }
        pending = (pid,board.changeCount,ProcessInfo.processInfo.systemUptime + 0.5)
        let poll = Timer(timeInterval:0.025,repeats:true) { [weak self] _ in self?.observe() }
        timer = poll
        RunLoop.main.add(poll,forMode:.common)
    }

    func observe() {
        guard let cut = pending else { return }
        guard ProcessInfo.processInfo.systemUptime < cut.limit, foreground() == cut.pid else {
            cancelPending()
            return
        }
        let count = board.changeCount
        guard count != cut.before else { return }
        cancelPending()
        if count == cut.before + 1 && board.types?.contains(.fileURL) == true {
            confirmed = (cut.pid,count)
        }
    }

    func ready(_ pid: pid_t) -> Bool {
        guard let copy = confirmed, copy.pid == pid, board.changeCount == copy.count else { return false }
        return board.types?.contains(.fileURL) == true
    }

    deinit { timer?.invalidate() }
}
