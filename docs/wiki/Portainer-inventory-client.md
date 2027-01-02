# Portainer inventory client

`PortainerInventoryClient` discovers environments and lists containers. For production, use `try PortainerInventoryClient(address:credentials:)` to create an authenticated client with the isolated HTTPS transport. Call `refreshDashboard()` to discover environments and load containers. Callers supplying their own transport can use `init(address:get:)` if it already checks HTTP status, or `init(http:address:)` to have the client check it.

Discovery uses `api/endpoints`. Container inventory accepts a discovered environment and uses `api/endpoints/{id}/docker/containers/json?all=1`. Both routes retain any proxy path in the server address. The existing discovery and inventory decoders interpret the responses. Transport and decoding errors propagate to the caller, and cancellation is checked before and after each GET.

The HTTP initializer passes only 2xx responses to the decoder. An empty list needs a JSON array (`[]`). A 204 response with no body fails decoding.

`PortainerInventoryHTTPError` distinguishes non-HTTP responses, authentication failures (401 and 403), redirects and other status codes. These errors omit response bodies and URLs. The transport must prevent automatic redirects. The client passes transport errors through unchanged.

## Portainer API keys

The production initializer requires an HTTPS address and a nonempty API key. The custom transport initializer `init(http:address:credentials:)` applies the same validation. The key must contain only printable ASCII characters without whitespace. Invalid input raises `PortainerInventoryConfigurationError` before the client makes a request.

The client sends `X-API-Key` on both routes and ignores other credential fields, including custom headers. The production transport uses system TLS trust, restricts requests to the configured origin, and blocks automatic redirects. Custom transports must enforce these protections themselves.
