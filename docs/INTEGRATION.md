# Integration notes

The browser bridge whitelists documented methods. Parameters cross as JSON and values return through Godot 3 JavaScript callbacks. The standalone SDK loader is the official script at game-cdn.poki.com. Browser delivery of WebAssembly is independent of SDK initialization, including a failed loader.

Use a separate scene-specific integration controller. Bring events together at the places where control changes, and keep gameplay rules in the game. Track user pause, focus and advertisements independently. In production, the SDK and its Inspector handle impression and monetization timing. If a browser SDK promise never settles after a real ad begins, the bridge has no documented way to cancel the ad safely.

Build the demo from the editor or run this test in Godot 3.6.3:

```sh
godot --path . --no-window --audio-driver Dummy -s res://tests/runtime.gd
```

A browser stub verifies the wiring only. Use the Inspector for platform validation and check the official requirements before release. If shipping a game directly on Poki, ask the Poki team before adding any third-party resource or external URL. Do not collect identifiable information. Never put analytics identifiers or personal data into the event log.

## Related integration

Poki's Godot guide links to [vkbsb/godot-poki-sdk](https://github.com/vkbsb/godot-poki-sdk), published under MIT. Its current README describes a shared Godot 3.4+/4 runtime and separate editor-plugin templates. This bridge was implemented independently from the public Poki API and tested specifically against Godot 3.6.3. No upstream or proprietary SDK code is bundled.
