import XCTest
@testable import DymeCore

final class SUNTests: XCTestCase {
    let zeroKeys = SUNKeys(metaRead: Array(repeating: 0, count: 16), fileRead: Array(repeating: 0, count: 16))!

    // MARK: AES-CMAC, RFC 4493 §4

    func testCMACMatchesRFC4493() {
        let key = Hex.decode("2b7e151628aed2a6abf7158809cf4f3c")!
        let m = Hex.decode("6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710")!
        XCTAssertEqual(Hex.encode(AES128.cmac(key: key, message: [])), "BB1D6929E95937287FA37D129B756746")
        XCTAssertEqual(Hex.encode(AES128.cmac(key: key, message: Array(m[0..<16]))), "070A16B46B4D4144F79BDD9DD04A287C")
        XCTAssertEqual(Hex.encode(AES128.cmac(key: key, message: Array(m[0..<40]))), "DFA66747DE9AE63030CA32611497C827")
        XCTAssertEqual(Hex.encode(AES128.cmac(key: key, message: m)), "51F0BEBF7E3B9D92FC49741779363CFE")
    }

    // MARK: NXP AN12196 example (factory all-zero keys)

    func testVerifiesNXPExample() throws {
        let url = URL(string: "https://example.com/tag?picc_data=EF963FF7828658A599F3041510671E88&cmac=94EED9EE65337086")!
        let reading = try SUNVerifier.verify(url: url, keys: zeroKeys).get()
        XCTAssertEqual(Hex.encode(reading.uid), "04DE5F1EACC040")
        XCTAssertEqual(reading.counter, 61)
        XCTAssertEqual(reading.tagID, "424-04DE5F1EACC040")
    }

    func testShortParameterNamesAndCustomScheme() throws {
        let url = URL(string: "dyme://sun?e=ef963ff7828658a599f3041510671e88&c=94eed9ee65337086")!
        XCTAssertTrue(SUNVerifier.isSUN(url))
        XCTAssertEqual(try SUNVerifier.verify(url: url, keys: zeroKeys).get().counter, 61)
    }

    func testRejectsTamperedSignature() {
        let url = URL(string: "dyme://sun?picc_data=EF963FF7828658A599F3041510671E88&cmac=94EED9EE65337087")!
        XCTAssertEqual(SUNVerifier.verify(url: url, keys: zeroKeys), .failure(.badSignature))
    }

    func testRejectsWrongKeys() {
        let url = URL(string: "dyme://sun?picc_data=EF963FF7828658A599F3041510671E88&cmac=94EED9EE65337086")!
        let other = SUNKeys(metaRead: Array(repeating: 1, count: 16), fileRead: Array(repeating: 0, count: 16))!
        XCTAssertEqual(SUNVerifier.verify(url: url, keys: other), .failure(.wrongKeyOrTag))
        let otherFile = SUNKeys(metaRead: Array(repeating: 0, count: 16), fileRead: Array(repeating: 2, count: 16))!
        XCTAssertEqual(SUNVerifier.verify(url: url, keys: otherFile), .failure(.badSignature))
    }

    func testNonSUNURLsAreNotSUN() {
        let classic = URL(string: "dyme://tag/v1/ABC?s=xyz")!
        XCTAssertFalse(SUNVerifier.isSUN(classic))
        XCTAssertEqual(SUNVerifier.verify(url: classic, keys: zeroKeys), .failure(.notSUN))
        XCTAssertEqual(SUNVerifier.verify(url: URL(string: "dyme://sun?e=12&c=34")!, keys: zeroKeys), .failure(.malformed))
    }

    // MARK: Replay protection

    func testCounterStoreAcceptsEachTapOnce() throws {
        let defaults = UserDefaults(suiteName: "SUNTests.\(UUID())")!
        let store = SUNCounterStore(defaults: defaults)
        let keys = SUNKeys(metaRead: (0..<16).map { UInt8($0) }, fileRead: (16..<32).map { UInt8($0) })!
        let uid: [UInt8] = [0x04, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66]

        let tap5 = try SUNVerifier.verify(url: mint(uid: uid, counter: 5, keys: keys), keys: keys).get()
        let tap6 = try SUNVerifier.verify(url: mint(uid: uid, counter: 6, keys: keys), keys: keys).get()

        XCTAssertTrue(store.accept(tap5))
        XCTAssertFalse(store.accept(tap5), "same message twice = copied URL")
        XCTAssertTrue(store.accept(tap6))
        XCTAssertFalse(store.accept(tap5), "older message after a newer one")
        XCTAssertEqual(store.lastCounter(for: tap6.tagID), 6)
    }

    func testSetupCodeRoundTrip() {
        let keys = SUNKeys(metaRead: (0..<16).map { UInt8($0) }, fileRead: (16..<32).map { UInt8($0) })!
        XCTAssertEqual(SUNKeys(setupCode: keys.setupCode), keys)
        XCTAssertEqual(SUNKeys(setupCode: " DYME424:" + Hex.encode(keys.metaRead).lowercased() + ":" + Hex.encode(keys.fileRead) + "\n"), keys)
        XCTAssertNil(SUNKeys(setupCode: "dyme424:00:11"))
    }

    /// Builds the URL a configured tag would emit (what the tag computes in hardware).
    private func mint(uid: [UInt8], counter: UInt32, keys: SUNKeys) -> URL {
        let ctr: [UInt8] = [UInt8(counter & 0xFF), UInt8(counter >> 8 & 0xFF), UInt8(counter >> 16 & 0xFF)]
        let plain: [UInt8] = [0xC7] + uid + ctr + [0xAA, 0xBB, 0xCC, 0xDD, 0xEE]
        let picc = AES128.encryptBlock(plain, key: keys.metaRead) // one block with IV 0: CBC == ECB
        let mac = SUNVerifier.sdmMAC(uid: uid, counterLSB: ctr, fileReadKey: keys.fileRead, input: [])
        return URL(string: "dyme://sun?picc_data=\(Hex.encode(picc))&cmac=\(Hex.encode(mac))")!
    }
}
