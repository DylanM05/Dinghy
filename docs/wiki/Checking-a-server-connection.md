# Check a server connection

If your container manager has a web interface, use Safari on your iPhone to check the network route before troubleshooting API access.

1. Connect to the same network you plan to use with Dinghy. To test access away from home, turn off Wi-Fi and connect your VPN over cellular.
2. Open the manager's HTTPS address, including any reverse proxy path. Leave passwords and API tokens out of the address.
3. Check that the expected sign-in page appears. If Safari warns about the certificate, check the hostname and certificate with the server administrator before signing in.

If the page loads on home Wi-Fi alone, check whether your VPN routes traffic to the server and resolves its hostname. A guest Wi-Fi network can also block access to other devices.

A sign-in page confirms that Safari can reach the web interface. API access may require a separate token or proxy rule.
