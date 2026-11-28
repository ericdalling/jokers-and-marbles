# ADR 001 — Native hosts and React browser controllers

Accepted for staged implementation ([#61](https://github.com/ericdalling/jokers-and-marbles/issues/61)).

SwiftUI hosts on iPhone, iPad, and Apple TV own the room lifecycle and the native 3D board. GameCore and HostSession remain the sole authorities for the rules, legal moves, state transitions, and public/private projections. The existing native controller and MultipeerConnectivity transport remain supported through physical acceptance and explicit approval of their removal.

## Components

- `Sources/GameCore` keeps deterministic rules and session logic independent of UI and sockets.
- `Apps/Shared` owns the native HTTP/WebSocket listener and adapts browser sessions to the same host coordinator used by the native board.
- `Web/Controller` owns the React, TypeScript, and Vite controller. Bundle its production assets in both native targets. The host serves the application and socket on the same LAN origin and the game runs offline.
- The host displays a browser join URL as a QR code with the room code visible throughout play. Manual joining uses the LAN address shown by the host and the room code. The room code identifies the room, and admission requires a scoped, expiring credential.

## Protocol and trust boundary

Version JSON envelopes for join, resume, lobby, snapshots, commands, events, and errors. Bind the authenticated socket to its seat and project snapshots specifically for that seat. Keep the deck and hands for other seats out of public messages and logs. The browser renders legal choices supplied by the host. The host checks every submitted move, including turn, revision, command ID, and legality. Bound payloads and rate, validate upgrade origins, and reject stale or duplicate effects. Resume the same seat with an expiring, revocable credential and require a fresh snapshot before enabling commands.

LAN clients are untrusted. A same-origin check and session credential constrain which clients can issue commands. Plain HTTP/WebSocket exposes messages and credentials to peers capable of observing or modifying traffic. Evaluate a deployment-compatible TLS approach and document the trust requirements before accepting a release candidate. TestFlight proof-of-concept use needs a trusted, isolated network.

## Delivery and rollback

1. Validate the embedded listener on physical iPhone, iPad, and Apple TV with Safari and Android Chrome before proceeding past the transport gate in #62.
2. Bundle the React build, then integrate the versioned adapter, recovery, legal moves, and board interactions.
3. Run native builds, protocol tests, and isolated browser sessions through a full game with either ruleset. Verify physical joining, reconnecting, and host lifecycle before accepting the replacement.
4. Keep the legacy controller available during the migration. Revert migration PRs through new PRs if needed. The pre-migration recovery ref is `backup/pre-react-autonomous-2026-11-28` at `f43ca738e409c82aba54b098181c069e05cd3775`.

The host foregrounds its listener during play. A suspended or terminated host may be unreachable, and process restart recovery requires separate validation.
