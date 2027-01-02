# Container inventory decoding

`ContainerInventory.decode(from:)` converts a Docker Engine container list JSON array into sorted `ContainerSummary` values. It accepts response data supplied by the caller and performs no network requests.

The decoder preserves labels, derives Compose stack and service names, maps states and status health, and records port mappings and creation dates. Missing optional fields use the same defaults as the reference Docker Engine client. Invalid required fields or malformed JSON throw a decoding error.

`ContainerInventory.search(_:query:)` filters supplied containers by name, image, or Compose stack name using case-insensitive matching. An empty query returns the supplied inventory. Search is local and makes no network requests.

Open **Explore demo** on the welcome screen to search sample containers offline. Each row shows the container’s state and health. A warning symbol and a short explanation identify faults.

`ContainerSummary.isFault` flags dead or restarting containers, unhealthy running containers, and containers that exited with a nonzero code. For example, `Exited (1)` triggers a warning. A zero, missing, or malformed exit code leaves the warning off. `faultReason` returns the explanation or `nil`.

![Demo dashboard grouped by Compose project](demo-dashboard.png)

Select a container in the demo or Portainer dashboard, including a search result or standalone container, to view its read-only details. The screen uses the inventory snapshot already loaded: name, state, health, any fault, image, ID, creation date, Compose project and service, and available port mappings. Missing optional metadata is omitted. Opening details does not inspect the container or make another request, and raw labels, status text, and environment variables are not displayed.
