# Container inventory decoding

`ContainerInventory.decode(from:)` converts a Docker Engine container list JSON array into sorted `ContainerSummary` values. It accepts response data supplied by the caller and performs no network requests.

The decoder preserves labels, derives Compose stack and service names, maps states and status health, and records port mappings and creation dates. Missing optional fields use the same defaults as the reference Docker Engine client. Invalid required fields or malformed JSON throw a decoding error.
