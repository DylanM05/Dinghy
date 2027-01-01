# Development standards

## Swift and project structure

Target iOS 17 or later with Swift 6 and SwiftUI. Keep networking, Docker models, and health checks in the DockerCore package so the app, widgets, and shortcuts can share them. Views display state and pass actions to the model.

Keep each server's API conventions in its client. Document the affected versions and the reason for any workaround. When proposing a dependency, explain what it adds beyond the platform frameworks and include its licence.

## Connections and credentials

- Store credentials in Keychain. Keep secrets out of URLs, logs, fixtures, and screenshots. Treat Compose files and container environment variables as sensitive.
- Verify the server's identity before sending credentials. Never forward them to another host on redirect. Apply the same certificate checks to widgets and shortcuts.
- If a trusted certificate changes, pause requests until the user reviews the new fingerprint in the app.
- Document external destinations and the data each receives. Keep analytics and tracking off by default.

## Container and stack actions

Identify the server, environment, and resource before issuing a command. Container names can repeat across hosts. Ask for confirmation before destructive changes.

Preserve existing settings when updating a stack. If the client can't read the current environment variables, stop the update before sending a replacement.

A timeout after a restart request leaves the outcome uncertain. Refresh the container state and tell the user what you could verify. Never replay the command automatically.

## Refresh and offline behaviour

Show the last successful reading with its timestamp when safe to cache. A failed inventory request leaves the container count unknown. Only a successful empty response can clear the list.

Apply independent results as they arrive. If stats time out, keep the new container list. Share identical reads, cancel unused log streams, and slow polling after repeated failures.

## Test a change

Keep the default suite offline. Use redacted fixtures and a controlled clock. Include a regression test for a bug fix when practical.

For each integration, test authentication, successful reads, malformed responses, and connection failures. Simulate a lost response to a write and assert that the client sends the command once. Run live tests only against disposable instances with test credentials.

Check relative links and preview changed Markdown. Update the [wiki](wiki/Home.md) alongside the feature it describes.
