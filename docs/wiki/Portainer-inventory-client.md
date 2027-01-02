# Portainer inventory client

Create a client with `try PortainerInventoryClient(address: address, credentials: credentials)`. Call `refreshDashboard()` to discover environments and load containers over HTTPS. When switching servers or credentials, cancel the refresh task and create a new client.

If you supply your own transport, use `init(address:get:)` when it already checks HTTP status or `init(http:address:)` to have the client check it.

Discovery uses `api/endpoints`. Container inventory accepts a discovered environment and uses `api/endpoints/{id}/docker/containers/json?all=1`. Both routes retain any proxy path in the server address. The existing discovery and inventory decoders interpret the responses. Transport and decoding errors propagate to the caller, and cancellation is checked before and after each GET.

The HTTP initializer passes only 2xx responses to the decoder. An empty list needs a JSON array (`[]`). A 204 response with no body fails decoding.

`PortainerInventoryHTTPError` distinguishes non-HTTP responses, authentication failures (401 and 403), redirects and other status codes. These errors omit response bodies and URLs. The transport must prevent automatic redirects. The client passes transport errors through unchanged.

## Portainer API keys

The production initializer requires an HTTPS address and a nonempty API key. The custom transport initializer `init(http:address:credentials:)` applies the same validation. The key must contain only printable ASCII characters without whitespace. Invalid input raises `PortainerInventoryConfigurationError` before the client makes a request.

The client sends `X-API-Key` on inventory routes and ignores other credential fields, including custom headers. The production transport uses system TLS trust, restricts requests to the configured origin, and blocks automatic redirects. Custom transports must enforce these protections themselves.

## Managed stacks

Call `stacks(in:)` with a discovered environment to read standalone Portainer-managed stack summaries. The client sends `GET api/stacks` with a `filters` query containing the numeric `EndpointID`, preserving the configured proxy path. It requires a positive numeric environment ID and verifies that every returned stack has a matching `EndpointId`, a positive unique ID, and a nonblank name. Invalid responses fail as a whole with `PortainerStackInventoryError.invalidResponse`; an empty JSON array returns an empty list.

Summaries include the ID, name, running or stopped status, and whether a non-null Git configuration exists. Git configuration, environment variables, project paths, and other response fields are not returned. Transport and HTTP errors propagate, and the shared fetch checks cancellation before and after the request. This API does not change dashboard refresh or modify stacks.
