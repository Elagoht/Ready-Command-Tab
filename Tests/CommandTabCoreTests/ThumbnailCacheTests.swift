import Testing
@testable import CommandTabCore

@Suite struct ThumbnailCacheTests {
    @Test func oldestImageIsDroppedWhenTheLimitIsExceeded() {
        var cache = ThumbnailCache<String>(byteLimit: 100)
        cache.insert("a", for: 1, bytes: 40)
        cache.insert("b", for: 2, bytes: 40)
        cache.insert("c", for: 3, bytes: 40)
        #expect(cache[1] == nil)
        #expect(cache[2] == "b")
        #expect(cache[3] == "c")
        #expect(cache.byteCount == 80)
    }

    @Test func replacingAnImageCountsItOnceAndMakesItNewest() {
        var cache = ThumbnailCache<String>(byteLimit: 100)
        cache.insert("a", for: 1, bytes: 40)
        cache.insert("b", for: 2, bytes: 40)
        cache.insert("a2", for: 1, bytes: 50)
        #expect(cache.byteCount == 90)
        cache.insert("c", for: 3, bytes: 30)
        #expect(cache[2] == nil)
        #expect(cache[1] == "a2")
    }

    @Test func closedWindowIsRemoved() {
        var cache = ThumbnailCache<String>(byteLimit: 100)
        cache.insert("a", for: 1, bytes: 40)
        cache.remove(1)
        cache.remove(9)
        #expect(cache[1] == nil)
        #expect(cache.byteCount == 0)
    }

    @Test func imageLargerThanTheLimitIsNotKept() {
        var cache = ThumbnailCache<String>(byteLimit: 100)
        cache.insert("a", for: 1, bytes: 40)
        cache.insert("huge", for: 2, bytes: 101)
        #expect(cache[2] == nil)
        #expect(cache[1] == "a")
    }
}
