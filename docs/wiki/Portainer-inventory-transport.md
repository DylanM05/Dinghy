# Portainer inventory transport

`PortainerInventoryTransport` provides the HTTP closure for `PortainerInventoryClient`.

```swift
let transport = PortainerInventoryTransport(address: address)
let client = PortainerInventoryClient(http: transport.data(for:), address: address)
```

It accepts only bodyless GET requests over HTTPS to the configured server's origin, matching scheme, host, and effective port. A proxy path in the address remains available to the inventory client. The session uses isolated configuration without cookies, credential storage, or response caching, and relies on system TLS trust. It refuses every redirect, including same-origin redirects, so the inventory client can report the original 3xx response.

Container log responses are streamed and cancelled when they exceed 1 MiB; other inventory requests retain their normal response handling. Custom transports must bound downloads themselves; the log decoder also rejects oversized bodies.

The caller supplies authentication. Call `invalidate()` when switching servers or credentials. It cancels outstanding requests and rejects new ones. The session closes when the transport is released.

Use this transport only for servers that rely on system trust. It does not apply profile settings or certificate pins.
