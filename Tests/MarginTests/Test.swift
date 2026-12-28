import Testing
import Cocoa
@testable import Margin
@MainActor @Test func serviceAndClipboard() throws {
    let b = NSPasteboard.withUniqueName()
    defer {b.releaseGlobally()}
    let a = NSPasteboardItem(), c = NSPasteboardItem()
    a.setString("old",forType:.string)
    a.setData(Data(#"{\rtf1 old}"#.utf8),forType:.rtf)
    c.setString("second",forType:.string)
    #expect(b.writeObjects([a,c]))
    let saved = try #require(Snapshot(b))
    serviceEdit(b){$0+"!"}
    #expect(b.string(forType:.string) == "old\nsecond!")
    let version = b.changeCount
    #expect(saved.restore(b,ifOwned:version))
    #expect(b.pasteboardItems?.last?.string(forType:.string) == "second")
    #expect(b.pasteboardItems?.first?.data(forType:.rtf) == Data(#"{\rtf1 old}"#.utf8))
    #expect(!saved.restore(b,ifOwned:version))
    serviceEdit(b){_ in nil}
    #expect(b.string(forType:.string) == "old\nsecond")
}
