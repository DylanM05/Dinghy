# Container inventory decoding

`ContainerInventory.decode(from:)` converts a Docker Engine container list JSON array into sorted `ContainerSummary` values. It accepts response data supplied by the caller and performs no network requests.

The decoder preserves labels, derives Compose stack and service names, maps states and status health, and records port mappings and creation dates. Missing optional fields use the same defaults as the reference Docker Engine client. Invalid required fields or malformed JSON throw a decoding error.

`ContainerInventory.search(_:query:)` filters supplied containers by name, image, or Compose stack name using case-insensitive matching. An empty query returns the supplied inventory. Search is local and makes no network requests.

`ContainerSummary.isFault` flags dead or restarting containers, running containers with unhealthy health, and exited containers whose status starts with a nonzero exit code (for example, `Exited (1)`). Zero, missing, or malformed exit codes do not indicate a fault. Health on non-running containers does not independently indicate a fault. `faultReason` provides the corresponding display text, or `nil` when there is no fault.

The welcome screen links to a read-only demo dashboard with sample containers. It supports the same search and displays container state and health and labels faults with a symbol and explanation without connecting to a server.

![Demo dashboard with six sample containers](demo-dashboard.png)
