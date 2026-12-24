import XCTest
import CryptoKit
import Security
@testable import PooToolsSecurity

final class PTSecurityTests: XCTestCase {
    private var originalClient: (any PTSecurityKeychainClient)!

    override func setUp() {
        super.setUp()
        originalClient = PTSecurity.keychainClient.current()
    }

    override func tearDown() {
        PTSecurity.keychainClient.replace(with: originalClient)
        super.tearDown()
    }

    func testSaveUsesProtectionOnlyOnAddAndUsesIdentityOnlyForLookup() throws {
        let client = RecordingKeychainClient(addStatus: errSecSuccess)
        PTSecurity.keychainClient.replace(with: client)

        try PTSecurity.save(
            Data("secret".utf8),
            options: PTKeychainOptions(service: "tests.security", account: "account")
        )

        XCTAssertEqual(client.addCalls.count, 1)
        let add = try XCTUnwrap(client.addCalls.first)
        XCTAssertNotNil(add[kSecAttrAccessible])
        XCTAssertNil(add[kSecAttrAccessControl])
        XCTAssertNotNil(add[kSecValueData])
        XCTAssertEqual(add[kSecAttrService] as? String, "tests.security")
        XCTAssertEqual(add[kSecAttrAccount] as? String, "account")
        XCTAssertEqual(client.updateCalls.count, 0)
    }

    func testDuplicateSamePolicyUpdatesDataWithoutPolicyAttributes() throws {
        let client = RecordingKeychainClient(addStatus: errSecDuplicateItem)
        client.matchingResult = NSDictionary(dictionary: [
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ])
        PTSecurity.keychainClient.replace(with: client)

        try PTSecurity.save(
            Data("new-secret".utf8),
            options: PTKeychainOptions(service: "tests.security", account: "account")
        )

        XCTAssertEqual(client.copyMatchingCalls.count, 1)
        XCTAssertEqual(client.updateCalls.count, 1)
        let lookup = try XCTUnwrap(client.copyMatchingCalls.first)
        XCTAssertNil(lookup[kSecAttrAccessible])
        XCTAssertNil(lookup[kSecAttrAccessControl])
        let update = try XCTUnwrap(client.updateCalls.first)
        XCTAssertNil(update.query[kSecAttrAccessible])
        XCTAssertNil(update.query[kSecAttrAccessControl])
        XCTAssertEqual(update.attributes[kSecValueData] as? Data, Data("new-secret".utf8))
    }

    func testExistingBiometryItemCannotBeSilentlyDowngraded() {
        let client = RecordingKeychainClient(addStatus: errSecDuplicateItem)
        client.matchingResult = NSDictionary(dictionary: [
            kSecAttrAccessControl: NSObject()
        ])
        PTSecurity.keychainClient.replace(with: client)

        XCTAssertThrowsError(
            try PTSecurity.save(
                Data("secret".utf8),
                options: PTKeychainOptions(service: "tests.security", account: "account")
            )
        ) { error in
            XCTAssertEqual(error as? PTSecurityError, .policyConflict)
        }
        XCTAssertEqual(client.updateCalls.count, 0)
    }

    func testReadDistinguishesMissingAndCancelledAuthentication() {
        let missing = RecordingKeychainClient(copyMatchingStatus: errSecItemNotFound)
        PTSecurity.keychainClient.replace(with: missing)
        XCTAssertThrowsError(
            try PTSecurity.read(options: PTKeychainOptions(service: "tests.security", account: "missing"))
        ) { error in
            XCTAssertEqual(error as? PTSecurityError, .itemNotFound)
        }

        let cancelled = RecordingKeychainClient(copyMatchingStatus: errSecUserCanceled)
        PTSecurity.keychainClient.replace(with: cancelled)
        XCTAssertThrowsError(
            try PTSecurity.read(options: PTKeychainOptions(service: "tests.security", account: "cancelled"))
        ) { error in
            XCTAssertEqual(error as? PTSecurityError, .userCancelled)
        }
    }

    func testInvalidSynchronizableBiometryCombinationFailsBeforeSecurityCall() {
        let client = RecordingKeychainClient(addStatus: errSecSuccess)
        PTSecurity.keychainClient.replace(with: client)

        XCTAssertThrowsError(
            try PTSecurity.save(
                Data("secret".utf8),
                options: PTKeychainOptions(service: "tests.security",
                                           account: "account",
                                           requiresBiometry: true,
                                           synchronizable: true)
            )
        ) { error in
            XCTAssertEqual(error as? PTSecurityError, .invalidInput)
        }
        XCTAssertTrue(client.addCalls.isEmpty)
    }

    func testEveryDeviceOnlyAccessibilityRejectsSynchronizableItems() {
        let client = RecordingKeychainClient(addStatus: errSecSuccess)
        PTSecurity.keychainClient.replace(with: client)

        let accessibilities: [PTKeychainAccessibility] = [
            .whenUnlockedThisDeviceOnly,
            .afterFirstUnlockThisDeviceOnly,
            .whenPasscodeSetThisDeviceOnly
        ]
        for accessibility in accessibilities {
            XCTAssertThrowsError(
                try PTSecurity.save(
                    Data("secret".utf8),
                    options: PTKeychainOptions(service: "tests.security",
                                               account: UUID().uuidString,
                                               accessibility: accessibility,
                                               synchronizable: true)
                )
            ) { error in
                XCTAssertEqual(error as? PTSecurityError, .invalidInput)
            }
        }
        XCTAssertTrue(client.addCalls.isEmpty)
    }

    func testExistingAccessControlCannotBeAssumedToBeCurrentBiometrySet() {
        let client = RecordingKeychainClient(addStatus: errSecDuplicateItem)
        client.matchingResult = NSDictionary(dictionary: [
            kSecAttrAccessControl: NSObject()
        ])
        PTSecurity.keychainClient.replace(with: client)

        XCTAssertThrowsError(
            try PTSecurity.save(
                Data("secret".utf8),
                options: PTKeychainOptions(service: "tests.security",
                                           account: "biometric-account",
                                           requiresBiometry: true)
            )
        ) { error in
            XCTAssertEqual(error as? PTSecurityError, .policyConflict)
        }
        XCTAssertTrue(client.updateCalls.isEmpty)
    }

    func testSynchronizableAndAccessGroupArePartOfTheIdentityQuery() throws {
        let client = RecordingKeychainClient(addStatus: errSecSuccess)
        PTSecurity.keychainClient.replace(with: client)

        try PTSecurity.save(
            Data("secret".utf8),
            options: PTKeychainOptions(service: "tests.security",
                                       account: "account",
                                       synchronizable: true,
                                       accessGroup: "TEAM.shared")
        )

        let query = try XCTUnwrap(client.addCalls.first)
        XCTAssertEqual((query[kSecAttrSynchronizable] as? NSNumber)?.boolValue, true)
        XCTAssertEqual(query[kSecAttrAccessGroup] as? String, "TEAM.shared")
    }

    func testAESGCMRoundTripRejectsWrongKeyTamperingAndInvalidKeyLength() throws {
        let plaintext = Data("PT6 security vector".utf8)
        let key = Data(repeating: 0x11, count: 32)
        let sealed = try PTSecurity.encrypt(plaintext, key: key)

        XCTAssertEqual(try PTSecurity.decrypt(sealed, key: key), plaintext)

        XCTAssertThrowsError(try PTSecurity.decrypt(sealed, key: Data(repeating: 0x22, count: 32))) { error in
            XCTAssertEqual(error as? PTSecurityError, .decryptionFailed)
        }

        var tampered = sealed
        tampered[tampered.index(before: tampered.endIndex)] ^= 0x01
        XCTAssertThrowsError(try PTSecurity.decrypt(tampered, key: key)) { error in
            XCTAssertEqual(error as? PTSecurityError, .decryptionFailed)
        }

        XCTAssertThrowsError(try PTSecurity.encrypt(plaintext, key: Data(repeating: 0x33, count: 31))) { error in
            XCTAssertEqual(error as? PTSecurityError, .invalidInput)
        }
    }

    func testHashHMACAndSigningVectorsRemainUsable() throws {
        let input = Data("PT6".utf8)
        XCTAssertEqual(PTSecurity.digest(input).count, 32)
        XCTAssertEqual(PTSecurity.digest(input, algorithm: .sha384).count, 48)
        XCTAssertEqual(PTSecurity.digest(input, algorithm: .sha512).count, 64)
        XCTAssertEqual(PTSecurity.hmacSHA256(input, key: Data(repeating: 0x44, count: 32)).count, 32)

        let keys = PTSecurity.makeSigningKey()
        let signature = try PTSecurity.sign(input, privateKey: keys.privateKey)
        XCTAssertTrue(try PTSecurity.verify(signature, data: input, publicKey: keys.publicKey))
        XCTAssertFalse(try PTSecurity.verify(signature, data: Data("other".utf8), publicKey: keys.publicKey))
    }
}

private final class RecordingKeychainClient: PTSecurityKeychainClient {
    struct UpdateCall {
        let query: [CFString: Any]
        let attributes: [CFString: Any]
    }

    let addStatus: OSStatus
    let copyMatchingStatus: OSStatus
    var matchingResult: CFTypeRef?
    var addCalls: [[CFString: Any]] = []
    var copyMatchingCalls: [[CFString: Any]] = []
    var updateCalls: [UpdateCall] = []

    init(addStatus: OSStatus = errSecSuccess, copyMatchingStatus: OSStatus = errSecSuccess) {
        self.addStatus = addStatus
        self.copyMatchingStatus = copyMatchingStatus
    }

    func add(_ query: [CFString: Any]) -> OSStatus {
        addCalls.append(query)
        return addStatus
    }

    func update(_ query: [CFString: Any], attributes: [CFString: Any]) -> OSStatus {
        updateCalls.append(UpdateCall(query: query, attributes: attributes))
        return errSecSuccess
    }

    func copyMatching(_ query: [CFString: Any], result: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus {
        copyMatchingCalls.append(query)
        result?.pointee = matchingResult
        return copyMatchingStatus
    }

    func delete(_ query: [CFString: Any]) -> OSStatus {
        errSecSuccess
    }
}
