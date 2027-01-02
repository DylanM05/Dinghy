# Container metrics and logs

Open a container from the dashboard or search results. Under **Activity**, choose **View metrics** or **View recent logs**. To try both screens offline, choose **Explore demo** and open **jellyfin**.

## Metrics

The first snapshot shows CPU usage, memory usage and limit, and cumulative network and disk totals. Tap **Refresh** to see average transfer rates between the last two successful samples. The demo uses simulated counters.

A rate is unavailable when a counter is missing or lower than in the previous sample. Other rates and totals remain visible.

![Sample metrics for jellyfin](container-metrics.png)

## Recent logs

The app requests the last 100 lines. Each entry identifies standard output, standard error or combined terminal output. Common credentials are masked, but logs can still contain sensitive information. Review the text before sharing it.

Use **Search logs** to find text without regard to case, and choose **All**, **stdout**, **stderr** or **combined** to filter by stream. Both filters apply locally to the current snapshot and remain in place when you refresh. If no entries match, tap **Clear filters** to show all entries again.

![Sample output and warning from the offline demo](container-logs.png)

## Refresh

Each screen loads once when you open it. Tap **Refresh** for a new snapshot. If a refresh fails, the previous snapshot stays visible. Tap **Retry** to try again.
