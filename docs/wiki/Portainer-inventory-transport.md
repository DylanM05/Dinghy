# Portainer inventory transport

`PortainerInventoryTransport` provides the HTTP closure for `PortainerInventoryClient`:

```swift
let transport = PortainerInventoryTransport(address: address)
let client = PortainerInventoryClient(http: transport.data(for:), address: address)
```

It accepts only bodyless GET requests over HTTPS to the configured server's origin (scheme, host and effective port). A proxy path in the address remains available to the inventory client. The session uses isolated configuration without cookies, credential storage or response caching, and relies on system TLS trust. It refuses every redirect, including same-origin redirects, so the inventory client can report the original 3xx response.

The caller owns authentication and the transport's lifetime. Retain it while the client is in use and call `invalidate()` to cancel outstanding requests and close the session; deinitialization also invalidates it. This transport does not bind requests to a profile, manage secrets, or provide certificate pinning or custom trust.
