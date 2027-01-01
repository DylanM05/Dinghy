# Portainer inventory client

`PortainerInventoryClient` discovers environments and reads container inventories using an injected asynchronous GET closure. The caller supplies authentication and validates HTTP status; the client has no live transport or credentials of its own.

Discovery uses `api/endpoints`. Container inventory accepts a discovered environment and uses `api/endpoints/{id}/docker/containers/json?all=1`. Both routes retain any proxy path in the server address. The existing discovery and inventory decoders interpret the responses. Transport and decoding errors propagate to the caller, and cancellation is checked before and after each GET.
