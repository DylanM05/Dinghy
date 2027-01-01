# Portainer inventory client

`PortainerInventoryClient` discovers environments and lists containers. The caller supplies the transport. Use `init(address:get:)` if the transport already checks HTTP status. Use `init(http:address:)` to have the client check it.

Discovery uses `api/endpoints`. Container inventory accepts a discovered environment and uses `api/endpoints/{id}/docker/containers/json?all=1`. Both routes retain any proxy path in the server address. The existing discovery and inventory decoders interpret the responses. Transport and decoding errors propagate to the caller, and cancellation is checked before and after each GET.

The HTTP initializer passes only 2xx responses to the decoder. An empty list needs a JSON array (`[]`). A 204 response with no body fails decoding.

`PortainerInventoryHTTPError` distinguishes non-HTTP responses, authentication failures (401 and 403), redirects and other status codes. These errors omit response bodies and URLs. The transport must prevent automatic redirects. The client passes transport errors through unchanged.

## Portainer API keys

Use `init(http:address:credentials:)` with an HTTPS address and a nonempty API key. The key must contain only printable ASCII characters without whitespace. Invalid input raises `PortainerInventoryConfigurationError` before the client makes a request.

The client sends `X-API-Key` on both routes and ignores other credential fields, including custom headers. Supply a transport that validates TLS certificates and blocks automatic redirects so the key stays on the configured server.
