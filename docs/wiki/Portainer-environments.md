# Portainer environments

Portainer environment discovery supports Docker Standard and Docker Agent endpoints (types 1 and 2). An endpoint is online when Portainer reports status 1; other status values are treated as offline.

Edge Standard and Edge Async endpoints (types 4 and 7) are skipped and counted. Live Docker proxy access and streaming logs require Standard or Agent endpoints. Other endpoint types are ignored.

`PortainerInventoryClient.testConnection()` asks Portainer for the environment list once. It counts supported environments, including offline ones, and reports how many Edge endpoints it skipped. A successful check confirms access to the list. Individual environments may still be unreachable.
