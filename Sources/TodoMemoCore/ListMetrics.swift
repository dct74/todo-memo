import CoreGraphics

/// Size rules shared by the menu bar panel and the desktop card: the list grows
/// with its content and stops growing at ten rows.
public enum ListMetrics {
    public static let maxVisibleRows = 10

    /// Height the list is allowed to take, given each row's measured height.
    public static func visibleHeight(
        rowHeights: [CGFloat],
        spacing: CGFloat,
        padding: CGFloat
    ) -> CGFloat {
        let rows = rowHeights.prefix(maxVisibleRows)
        guard !rows.isEmpty else { return padding }
        return rows.reduce(0, +) + spacing * CGFloat(rows.count - 1) + padding
    }

    /// True when the list has to scroll because it outgrew the ten-row cap.
    public static func needsScrolling(rowHeights: [CGFloat]) -> Bool {
        rowHeights.count > maxVisibleRows
    }
}
