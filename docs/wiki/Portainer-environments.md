# Portainer environments

Portainer environment discovery supports Docker Standard and Docker Agent endpoints (types 1 and 2). An endpoint is online when Portainer reports status 1; other status values are treated as offline.

Edge Standard and Edge Async endpoints (types 4 and 7) are skipped and counted. Live Docker proxy access and streaming logs require Standard or Agent endpoints. Other endpoint types are ignored.

The read-only connection check uses environment discovery and reports the number of supported environments, including offline ones. When Edge endpoints are present, it also reports how many were skipped. A successful check confirms discovery succeeded; it does not verify connectivity to each environment.
