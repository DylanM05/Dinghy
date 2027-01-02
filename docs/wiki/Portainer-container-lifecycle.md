# Portainer container lifecycle

`PortainerContainerLifecycleClient` sends a single authenticated HTTPS POST through the Portainer Docker proxy for start, stop, restart, pause, or unpause. Stop and restart use a 10-second timeout. It requires a positive environment ID and a full 64-character lowercase hexadecimal container ID. The production session uses isolated configuration and rejects redirects; the inventory transport remains GET-only.

A 204 means completed; 304 means unchanged only for start and stop. After dispatch, cancellation, transport failures, and any other response leave the outcome unknown. Check container state before deciding whether to try again; the client never automatically retries. Errors do not include response bodies or underlying transport details. Injected transports must enforce HTTPS and reject redirects.
