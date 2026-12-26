import CoreGraphics

/// Places items in rows from the top left (y grows downwards). Rows are centred on the widest one.
public func gridLayout(sizes: [CGSize], maxWidth: CGFloat, spacing: CGFloat) -> [CGRect] {
    var rows: [[CGRect]] = []
    var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
    for size in sizes {
        let width = min(size.width, maxWidth)
        if rows.isEmpty || x + width > maxWidth {
            if !rows.isEmpty { y += rowHeight + spacing }
            rows.append([])
            x = 0
            rowHeight = 0
        }
        rows[rows.count - 1].append(CGRect(x: x, y: y, width: width, height: size.height))
        x += width + spacing
        rowHeight = max(rowHeight, size.height)
    }
    let widest = rows.compactMap { $0.last?.maxX }.max() ?? 0
    return rows.flatMap { row in
        let inset = ((widest - (row.last?.maxX ?? 0)) / 2).rounded(.down)
        return row.map { $0.offsetBy(dx: inset, dy: 0) }
    }
}
