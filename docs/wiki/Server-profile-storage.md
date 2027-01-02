# Server profile storage

Dinghy keeps profile metadata in UserDefaults and credentials in Keychain. Keep passwords, API keys and custom header values out of profile names and addresses.

## Saving and deleting profiles

`ServerStore` reads the original JSON format under `dinghy.servers.v1`, including profiles without an accepted certificate. It stores the active server UUID under `dinghy.activeServerId.v1`. Deleting the active server clears that selection. Selecting a deleted server throws `serverNotFound` and leaves the current selection unchanged.

A missing profile list starts empty. If the list is unreadable, `loadServers()` returns an empty list and connection checks fail. Saves and deletes throw before changing either store. The store encodes changes before updating Keychain and writes the profile list last.

Profile and linked Tugtainer addresses must be valid HTTP or HTTPS server addresses without embedded credentials, queries or fragments. An empty address is also accepted for legacy demo profiles. Invalid addresses are rejected before either store changes.

Saving a profile drops certificate pins that no longer match its HTTPS host, port or trust settings. Switching back to the old address does not restore a discarded pin.

## Credentials and active connections

Saving new credentials for a live server writes a matching revision to the profile and Keychain. A profile edit with `credentials: nil` keeps the existing credentials, even when the address changes. Supply replacement credentials when switching to a different server.

Loading credentials requires a current profile and matching Keychain revision. The returned credentials omit the internal revision. Demo profiles ignore credentials. Converting a live profile to a demo deletes its Keychain entry.

A rename keeps the connection current. Changes to demo mode, credential revision, address, backend, authentication method, TLS review or certificate invalidate it. A JWT refresh can update the token only while the connection and stored revision still match. It leaves the revision unchanged, including for legacy credentials where both revisions are absent.

## Locking

Share one store instance within the app. For cooperating processes, pass the same `credentialLockURL` to serialize profile edits, active selection writes, credential reads and token updates with an advisory file lock. This lock does not make UserDefaults and Keychain a single transaction.
