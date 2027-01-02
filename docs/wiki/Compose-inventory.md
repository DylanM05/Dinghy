# Compose inventory

`ComposeInventory.group(containers:)` groups containers by Compose project without contacting Docker. Containers with a missing or empty project name appear in the standalone list.

Project names match regardless of case. The first spelling in the input becomes the display name. Projects, members and standalone containers sort alphabetically without regard to case. Ties keep their input order.

A project is running if all members run, stopped if none run, and partial otherwise. The group reads the first nonempty value of each Compose label in sorted member order. It reports the working directory and the filename of the first configuration file when available.

The Portainer and demo dashboards show each project’s status above its containers. Containers without a project appear under **Standalone**. Search shows matching containers in a single list. Clear the search to see the groups again.

If a Portainer refresh fails, the dashboard keeps the last successful groups for the same environment only. Switching environments clears them while the new inventory loads.
