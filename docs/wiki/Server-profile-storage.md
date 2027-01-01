# Server profile storage

`ServerStore` saves server profiles in `UserDefaults` and stores credentials in the Keychain. It tracks credential revisions and connection settings so stale requests cannot read replacement secrets or overwrite newer tokens.

## Storage keys

`ServerStore` keeps two keys in `UserDefaults`.

- `dinghy.servers.v1` stores the JSON array of `ServerProfile` values with ISO 8601 date coding.
- `dinghy.activeServerId.v1` stores the active server UUID string.

`ServerStore` decodes older `dinghy.servers.v1` records that omit `acceptedCertificate`. A missing profiles key is treated as an empty list. Malformed JSON or a value of the wrong type causes throwing profile operations to fail before changing defaults or Keychain; `loadServers` returns an empty list and `isConnectionCurrent` returns `false`. Secrets never go into `UserDefaults`. When `saveServer` writes both metadata and credentials, it encodes the updated profile array first, mutates the Keychain next, and writes `UserDefaults` last. An encoding or Keychain error leaves `UserDefaults` unchanged.

## Credential revisions

Each `saveServer` call with credentials assigns a new UUID to both `ServerProfile.credentialRevision` and `ServerCredentials.revision`. Calling `saveServer` with `nil` credentials preserves the existing revision. Calling `saveCredentials` requires an existing server ID, throws `ServerStoreError.serverNotFound` otherwise, and delegates to the same revision rotation path.

`loadCredentials` validates the profile snapshot and its Keychain revision inside a single lock acquisition. It throws `ServerStoreError.configurationChanged` if the stored profile changed or if the Keychain revision differs. `loadCredentials` clears `revision` to `nil` on the returned `ServerCredentials`.

## Certificate pin cleanup

Before persisting a profile, `saveServer` calls `dropUnusableCertificates`. It removes any pin whose host, port, scheme, or `allowInsecureTLS` setting no longer matches. Restoring the old URL later does not bring a dropped pin back.

## Demo profile isolation

Demo profiles keep `credentialRevision` set to `nil`. Saving or deleting a demo profile skips Keychain writes and deletes, and loading credentials for a demo profile returns `nil` without calling `keychain.load`. Converting an existing non-demo profile to demo clears its `credentialRevision` and deletes its prior Keychain item.

## Active connections and JWT persistence

`isConnectionCurrent` returns `true` only when the stored profile still matches `isDemo`, `credentialRevision`, `baseURL`, `backendType`, `authMethod`, `allowInsecureTLS`, and `acceptedCertificate`. Changing the display name leaves the connection current.

`persistJWT` updates `jwtToken` in place without rotating `credentialRevision`. It returns early without writing when the profile is a demo profile, lacks a revision, fails `isConnectionCurrent`, or does not match the revision stored in Keychain.

Deleting a server removes its profile from `dinghy.servers.v1`, deletes its Keychain entry if it is not a stored demo profile, and clears `dinghy.activeServerId.v1` when the deleted ID is active.

## Cross-process locking

`ServerStore` guards all operations with an in-process `NSLock`. Passing a `credentialLockURL` adds an advisory `flock` lock on that file, opened with mode `0o600`, for callers that share `UserDefaults` and Keychain across processes. Failures to open or lock the file throw `POSIXError(.EIO)`.
