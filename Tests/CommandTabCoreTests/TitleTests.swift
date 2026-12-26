import Testing
@testable import CommandTabCore

@Suite struct TitleTests {
    @Test(arguments: [
        ("Chat\nSecond line\r\nThird", "Chat Second line Third"),
        ("Column\tand\u{2028}separator", "Column and separator"),
        ("  Notes  ", "Notes"),
        ("main.swift — project", "main.swift — project"),
        ("\n \n", ""),
    ])
    func titleFitsOnOneLine(title: String, expected: String) {
        #expect(oneLine(title) == expected)
    }
}
