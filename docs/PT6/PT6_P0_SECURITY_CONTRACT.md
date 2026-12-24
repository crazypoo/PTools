# PT6-P0 Security contract

This document is the PTools 6.0.0 source-of-truth for the `PooToolsSecurity`
boundary used by `PTSecurity`.

## Keychain identity and protection

`PTKeychainOptions(service:account:)` defines the record identity. The lookup
query contains only `kSecClass`, `kSecAttrService`, and `kSecAttrAccount`.
`kSecAttrAccessible` and `kSecAttrAccessControl` are write attributes; they are
never used to locate an existing record.

`requiresBiometry` creates a `biometryCurrentSet` access control. If an existing
record has a different protection shape, `PTSecurity.save` throws
`PTSecurityError.policyConflict` and does not update, downgrade, or silently
recreate the item. A caller that intentionally changes protection must perform
a separately reviewed migration or explicit delete/recreate flow.

## Read, delete, and authentication errors

- `itemNotFound` means no matching record exists.
- `authenticationRequired` means the OS requires authentication or rejected it.
- `userCancelled` means the user cancelled the authentication prompt.
- `keychain(OSStatus)` is reserved for an unexpected Security.framework status.

None of these failures is converted into a successful empty value, and no
secret or Keychain payload is included in the error text.

## Encryption compatibility

New PTools-owned encryption uses CryptoKit AES-GCM with a 16-, 24-, or 32-byte
key and the combined nonce/ciphertext/tag envelope returned by CryptoKit. The
removed 5.x `PTDataEncryption` and `PooToolsDataEncrypt` implementation is not
reintroduced as a public wrapper. The current checkout contains no supported
legacy envelope reader or migration metadata, so compatibility migration is
not claimed; hosts holding legacy data must migrate it explicitly before
switching to the 6.0 API.

## Test boundary

`PToolsSecurityTests` injects a small Security client to assert lookup/write
attribute separation, duplicate updates, policy conflicts, missing/cancelled
authentication, AES-GCM round trips, tamper rejection, hashes, HMAC and signing.
Face ID, Touch ID, lock-state and device Keychain behavior remain real-device
checks owned by Jax.
