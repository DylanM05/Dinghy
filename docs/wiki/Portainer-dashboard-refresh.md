# Portainer dashboard refresh

`PortainerInventoryClient.refreshDashboard(requestedEnvironmentID:)` looks for the requested environment among the supported endpoints. If the caller omits the ID or the ID no longer matches, the client selects the first supported environment in discovery order. It tries to load containers even when Portainer marks that environment offline.

The result keeps the discovery list and any note about skipped Edge environments. Check `selectedEnvironment` to distinguish two empty results.

- A nil selection means discovery found no supported environment. The client skipped the container request.
- A selected environment with an empty list means the request succeeded and returned no containers.

Transport errors, decoding failures and cancellation propagate to the caller.

## Connect from the app

Choose **Connect to Portainer** on the welcome screen. Enter the HTTPS address and API key, then tap **Connect**. Dinghy keeps the key in memory for this session. Changing the address clears the key field. Return to the form to end the session.

The dashboard shows the first supported environment and its containers. Search by name, image, or stack. Tap **Refresh** to reload the list. If a refresh fails, the previous list stays visible with its timestamp. To try again, tap **Retry** or go back to change the connection details. Leaving the dashboard cancels the request.

![Portainer dashboard with sample containers](portainer-dashboard.png)
