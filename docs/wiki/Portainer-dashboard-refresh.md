# Portainer dashboard refresh

`PortainerInventoryClient.refreshDashboard(requestedEnvironmentID:)` looks for the requested environment among the supported endpoints. If the caller omits the ID or the ID no longer matches, the client selects the first supported environment in discovery order. It tries to load containers even when Portainer marks that environment offline.

The result keeps the discovery list and any note about skipped Edge environments. Check `selectedEnvironment` to distinguish two empty results.

- A nil selection means discovery found no supported environment. The client skipped the container request.
- A selected environment with an empty list means the request succeeded and returned no containers.

Transport errors, decoding failures and cancellation propagate to the caller.

## Connect from the app

Choose **Connect to Portainer** on the welcome screen. Enter the HTTPS address and API key, then tap **Connect**. Dinghy keeps the key in memory for this session. Changing the address clears the key field. Return to the form to end the session.

The dashboard initially selects the first supported environment. Use the **Environment** picker to switch among discovered Standard and Agent environments, including when the initial container request fails. The choice lasts only for the current session. Switching clears the previous environment’s inventory while the new one loads. Search by name, image, or stack.

Tap **Refresh** to rediscover environments and reload containers. The selected environment is retained by ID even if discovery order or its name changes; if it is removed, the first supported environment is selected. If loading fails, the last successful inventory for that same environment stays visible with its timestamp. Tap **Retry** to try again or go back to change the connection details. Leaving the dashboard cancels the request.

![Portainer dashboard with sample containers](portainer-dashboard.png)
