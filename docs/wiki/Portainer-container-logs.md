# Recent container logs

Call `fetchRecentLogs(in:containerID:tail:)` for a finite snapshot through the existing Portainer transport. The tail defaults to 100 and is clamped to 1–500. The request enables stdout, stderr and timestamps, and disables follow. Each returned line identifies stdout, stderr or combined TTY output; timestamps remain in the text.

Responses larger than 1 MiB and malformed Docker frames are rejected. The transport buffers the response before this limit is checked. ANSI escapes are removed and the client masks the rest of a line after a recognized credential field. This is a best-effort safeguard, and logs may contain other sensitive information. Errors do not expose server response bodies or transport details.
