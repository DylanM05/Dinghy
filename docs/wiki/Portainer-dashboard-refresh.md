# Portainer dashboard refresh

`PortainerInventoryClient.refreshDashboard(requestedEnvironmentID:)` discovers environments, selects the requested supported environment when present, or falls back to the first supported environment in discovery order. Offline environments remain eligible. It then loads that environment's containers using the existing read-only inventory client.

The result includes the complete discovery result, including its skipped Edge environment note, the selected environment, and its containers. When no supported environment exists, the selection is `nil` and no container request is made. A selected environment with an empty container list represents a successful empty inventory. Transport, decoding, and cancellation errors propagate to the caller.
