/// Some apps put line breaks in their window titles, which would not fit in a tile.
public func oneLine(_ title: String) -> String {
    title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
}
