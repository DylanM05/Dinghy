# Portainer inventory client

`PortainerInventoryClient` discovers environments and reads container inventories using an injected asynchronous GET closure. The caller supplies authentication. The `get:` initializer expects the caller to check HTTP status; the `http:address:` initializer accepts a request and response transport and checks the status itself. The client has no built-in transport or credentials.

Discovery uses `api/endpoints`. Container inventory accepts a discovered environment and uses `api/endpoints/{id}/docker/containers/json?all=1`. Both routes retain any proxy path in the server address. The existing discovery and inventory decoders interpret the responses. Transport and decoding errors propagate to the caller, and cancellation is checked before and after each GET.

The HTTP initializer sends GET requests and accepts only 2xx responses. It reports non-HTTP responses, 401/403 authentication failures, redirects, and other statuses as `PortainerInventoryHTTPError` cases. Errors contain no response body or URL. The injected transport is responsible for preventing redirects from being followed; the client does not configure a session. Transport errors and cancellation propagate.
