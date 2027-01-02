# Portainer dashboard refresh

`PortainerInventoryClient.refreshDashboard(requestedEnvironmentID:)` looks for the requested environment among the supported endpoints. If the caller omits the ID or the ID no longer matches, the client selects the first supported environment in discovery order. It tries to load containers even when Portainer marks that environment offline.

The result keeps the discovery list and any note about skipped Edge environments. Check `selectedEnvironment` to distinguish two empty results.

- A nil selection means discovery found no supported environment. The client skipped the container request.
- A selected environment with an empty list means the request succeeded and returned no containers.

Transport errors, decoding failures and cancellation propagate to the caller.

The welcome screen also offers a read-only Portainer connection. Enter an HTTPS address and API key, then tap Connect. The key is held only in memory for the session and is cleared when the address changes or the dashboard is closed. The dashboard displays the selected environment, any skipped Edge note, and either its containers or an explanation when no supported environment is available. Failures show fixed messages without server response details; Retry starts a new refresh. Leaving the dashboard cancels its refresh.
