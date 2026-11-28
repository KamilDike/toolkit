struct Selection {
    private(set) var count: Int
    private(set) var index: Int

    init(count: Int, index: Int = 0) {
        let normalizedCount = max(0, count)
        self.count = normalizedCount
        self.index = normalizedCount == 0 ? 0 : min(max(0, index), normalizedCount - 1)
    }

    mutating func move(backwards: Bool) {
        guard count > 0 else { return }
        index = backwards
            ? (index - 1 + count) % count
            : (index + 1) % count
    }
}
