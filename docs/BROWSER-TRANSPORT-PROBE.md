# Browser transport probe

This diagnostic runs a separate three-seat Classic fixture against GameCore. It serves the bundled React entry point and runs one legal marble move after the browser presents the credential. The host lobby and existing native controllers remain available.

## Physical acceptance record

Repeat on an iPhone, an iPad, and an Apple TV running the probe build. Test each host with Safari on another Apple device and Chrome on Android.

1. Connect the host and browser devices to the same trusted LAN. Obtain the host's current IPv4 address from its network settings.
2. Open Host Mode, choose **Browser transport test**, enter the host address, and select **Start test**.
3. Wait for the listener to report that it is ready, scan the QR code, and tap **Test host connection**. Record the OS, browser, and whether the page reports a legal move and revision.
4. Try the consumed code again. Stop and restart the probe to generate another code. Verify that an expired code fails, and that moving the host app to the background stops the listener.
5. Repeat with internet disconnected and the LAN still available. Check permission denied, incorrect host address, network isolation, and port conflicts. Record any failure separately.
6. Record IPv6-only reachability as pending. This first probe binds to a user-entered IPv4 address.

HTTP and WebSocket traffic is plaintext. Use a trusted test network. The probe uses a single-use credential with a five-minute admission window. It exercises a fixture move, and live room admission, private hands, player commands, and reconnection require the versioned adapter.
