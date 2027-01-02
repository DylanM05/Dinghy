# Portainer container commands

DockerCore can start, stop, restart, pause or unpause one container through Portainer. Use a positive environment ID and the full 64-character lowercase hexadecimal container ID. Stop and restart allow ten seconds for graceful shutdown.

The client sends one authenticated HTTPS POST and rejects redirects. HTTP 204 confirms completion. For start and stop, HTTP 304 means the container was already in the requested state.

If the response is lost or unexpected, the client reports an unknown outcome. It also does this if you cancel after dispatch. Check the container state before trying again. The client does not retry commands automatically.
