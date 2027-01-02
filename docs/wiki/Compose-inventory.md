# Compose inventory

`ComposeInventory.group(containers:)` groups supplied `ContainerSummary` values by their Compose project name and returns projects and standalone containers. It is a read-only, local operation; it does not discover projects or contact Docker.

Project names are grouped case-insensitively, retaining the spelling of the first member in the supplied inventory. Projects, their members, and standalone containers are sorted by name without regard to case; ties preserve input order. Containers with a missing or empty project name are standalone.

A project is running when all its containers are running, stopped when none are running, and partial otherwise. The first nonempty Compose config-files and working-directory labels in sorted member order supply the first config file's basename and the project path, when available. This works with containers returned by `ContainerInventory.decode(from:)`.
