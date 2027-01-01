# Portainer inventory client

`PortainerInventoryClient` discovers environments and lists containers. The caller supplies the transport and authentication. Use `init(address:get:)` if the transport already checks HTTP status. Use `init(http:address:)` to have the client check it.

Discovery uses `api/endpoints`. Container inventory accepts a discovered environment and uses `api/endpoints/{id}/docker/containers/json?all=1`. Both routes retain any proxy path in the server address. The existing discovery and inventory decoders interpret the responses. Transport and decoding errors propagate to the caller, and cancellation is checked before and after each GET.

The HTTP initializer passes only 2xx responses to the decoder. An empty list needs a JSON array (`[]`). A 204 response with no body fails decoding.

`PortainerInventoryHTTPError` distinguishes non-HTTP responses, authentication failures (401 and 403), redirects and other status codes. These errors omit response bodies and URLs. The transport must prevent automatic redirects. The client passes transport errors through unchanged.

For API-key authentication, `init(http:address:credentials:)` requires an HTTPS address and a nonempty API key containing only printable ASCII characters without whitespace. It sends the key as `X-API-Key` on both routes and ignores other credential fields, including custom headers. Invalid configuration throws `PortainerInventoryConfigurationError` before transport is invoked. The caller-provided transport must enforce TLS and prevent automatic redirects; the client cannot enforce either policy after handing off a request. No live session is created by this initializer.
