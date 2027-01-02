# Portainer container inspection

`inspectContainer(in:containerID:)` reads Docker's container JSON through the Portainer proxy. It requires a 1–64 character lowercase hexadecimal ID and an exact match with the returned `Id`; use the full ID returned by inventory. The request preserves the server's proxy prefix and makes no changes to the container.

The result contains restart policy, TTY, sorted network names and mount destinations, memory limit, exit code and OOM-killed state. Missing restart policy and TTY default to `no` and `false`; a missing or zero memory limit is nil. Environment, labels, command, state error and health logs are not exposed. Errors are represented by `ContainerInspectionError`, except cancellation, which propagates.
