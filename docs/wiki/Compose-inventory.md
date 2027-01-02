# Compose inventory

`ComposeInventory.group(containers:)` groups containers by Compose project without contacting Docker. Containers with a missing or empty project name appear in the standalone list.

Project names match regardless of case. The first spelling in the input becomes the display name. Projects, members and standalone containers sort alphabetically without regard to case. Ties keep their input order.

A project is running if all members run, stopped if none run, and partial otherwise. The group reads the first nonempty value of each Compose label in sorted member order. It reports the working directory and the filename of the first configuration file when available.

The Portainer and offline demo dashboards show each Compose project as a section with its aggregate status, followed by a standalone section when needed. A nonblank search shows flat matching containers instead. Portainer groups each successful inventory response once; a failed refresh retains the last grouping, and changing environments clears it until the new inventory arrives.
