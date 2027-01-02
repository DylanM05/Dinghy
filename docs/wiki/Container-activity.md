# Container activity

Open a container from the dashboard, including search results, and choose **View metrics** or **View recent logs**. Each screen requests a snapshot only when opened. Refresh fetches a new snapshot; failures offer retry and retain the last successful snapshot. Leaving the screen cancels or invalidates pending work.

Metrics show CPU, memory usage and limit, cumulative network and block counters, and capture time. Unavailable values are labeled. Recent logs show the stream source and literal text; an empty snapshot is labeled. Logs can contain sensitive information even after server-side or client-side filtering, so review them before sharing.

The demo uses synthetic local samples and makes no network requests. Connected snapshots use the current session and selected environment.
