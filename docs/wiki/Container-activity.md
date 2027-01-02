# Container metrics and logs

Open a container from the dashboard or search results. Under **Activity**, choose **View metrics** or **View recent logs**. To try both screens offline, choose **Explore demo** and open **jellyfin**.

## Metrics

Check the capture time, CPU usage, memory usage and memory limit. Network and disk totals show cumulative bytes. Tap **Refresh** after the first sample to see network and disk transfer rates in bytes per second, calculated between successful captures. Rates appear as **Not available** when a counter is missing or has reset. The cumulative totals remain visible; a missing total also appears as **Not available**. Demo refreshes use synthetic samples to illustrate rates.

![Sample metrics for jellyfin](container-metrics.png)

## Recent logs

The app requests the last 100 lines. Each entry identifies standard output, standard error or combined terminal output. Common credentials are masked, but logs can still contain sensitive information. Review the text before sharing it.

![Sample output and warning from the offline demo](container-logs.png)

## Refresh

Each screen loads once when you open it. Tap **Refresh** for a new snapshot. If a refresh fails, the previous snapshot stays visible. Tap **Retry** to try again.
