# Godot Poki SDK Community Bridge

An independent MIT-licensed integration for the Poki HTML5 SDK. It is not affiliated with or endorsed by Poki. Verified with Godot **3.6.3**. The official SDK is loaded at runtime from Poki and is not included in this repository.

## Quick start

1. Download the addon ZIP and copy `addons/poki_sdk` into the game.
2. Enable **Poki SDK Community** under **Project → Project Settings → Plugins**. The editor adds the `PokiSDK` autoload if the name is free.
3. In the **Poki SDK** dock, choose **Add Poki HTML5 preset**, then reload the project. Existing export presets are preserved. For manual setup, add `poki_sdk.gd` as the `PokiSDK` autoload and set the HTML5 preset's custom shell to `res://addons/poki_sdk/poki.html`.
4. Use **GLES2**, install the matching official export templates, select the standard (single-threaded) HTML5 template, and use canvas resize policy **Adaptive**. Use `poki` as a custom export feature. Export a release build named `index.html`.
5. Open that export folder in the [Poki Inspector](https://inspector.poki.dev/) and check the event log, ad scenarios, mobile controls, loading and scaling.

To disable, turn off the editor plugin. It removes its own autoload. The explicit export preset remains so an editor change cannot remove a working release configuration. Delete it manually if uninstalling. A manually configured autoload can also be removed from Project Settings.

## Game lifecycle

When the first menu is usable, call `PokiSDK.loading_finished()` once. Call `start_gameplay()` at the first player action. Call `stop_gameplay()` when the player loses control, pauses, finishes, or leaves. Resume and retry use a natural commercial opportunity before control is returned. A background attract mode usually does not count as player gameplay. An SDK rejection or unavailable shell never prevents normal play.

```gdscript
func player_can_play():
    PokiSDK.start_gameplay()

func on_death():
    PokiSDK.stop_gameplay()
    $GameOver.show()

func on_retry():
    PokiSDK.commercial_then(self, "restart_round")

func restart_round():
    # Reset the board, then resume once the player can interact.
    $GameOver.hide()
    PokiSDK.start_gameplay()
```

`commercial_then` refuses duplicate requests and invokes its continuation only while the owner still exists in the tree. For a changing scene, supply a node owned by that scene.

## API

| Method | Result or behavior |
| --- | --- |
| `loading_finished()` | One loading event for the page lifetime |
| `start_gameplay()`, `stop_gameplay()` | Idempotent lifecycle events |
| `commercial_break()`, `rewarded_break()` | Request or null if an ad is blocked by active gameplay or another request |
| `commercial_then(owner, method)` | Boolean acceptance and scene-safe completion |
| `shareable_url(params)`, `get_url_param(name)` | Request delivering URL or parameter in `result.value` |
| `move_pill(percent, offset_px)` | Request to reposition the mobile Poki Pill |
| `open_external_link(url)` | Approved HTTPS links only. Call directly from the user gesture |
| `measure(category, what, action)` | Public Poki Game Events. Forward stable identifiers, never personal data |
| `is_ready()`, `is_ad_running()`, `is_gameplay_active()` | State queries |
| `export_event_log(path)` | Godot error code for writing the bounded debug log |

Initialization is automatic. Signals are `sdk_ready`, `sdk_unavailable(reason)`, `sdk_error(operation, reason)`, `state_changed(state)`, `gameplay_changed(active)`, `ad_started(kind)`, `ad_finished(kind, result)`, `rewarded_result(granted)`, and `shareable_url_received(url)`.

Requests emit `completed(result)` once and retain the result for late readers. The result has `ok`, `phase` (`done`, `error` or `unavailable`), `value`, `shown` and `rewarded`. A successful commercial opportunity can return `shown=false`. Register the completion as soon as the request returns. A synchronous external-link gesture is forwarded immediately but completion is deferred by the bridge.

```gdscript
func on_explicit_reward_choice():
    var request = PokiSDK.rewarded_break()
    if request == null:
        return
    var result = yield(request, "completed")
    if result.rewarded:
        grant_optional_reward_once()
```

Keep a free continue action visible next to the clearly labeled video action. Handle declining or an unavailable ad silently. This wrapper does not implement optional accounts, AUDS, networking or storage services.

## Ad guards and debugging

Default safeguards are SceneTree pause, GUI and canvas input blocking, and Master-bus mute for the pending request. The prior state is restored on completion or rejection. Override with `poki_sdk/pause_tree`, `poki_sdk/block_input`, and `poki_sdk/mute_audio` boolean project settings. Scenes with nodes that deliberately process in pause should also check `is_ad_running()` in their input and custom clocks. If another system manages suspension, let it own the relevant setting and coordinate it separately.

For a **debug** run outside a Poki-feature export, set `poki_sdk/mock` to `finished`, `declined`, `empty`, `error`, `unavailable` or `duplicate`. Set `poki_sdk/logging=true` to retain the last 256 events and export them to `user://poki-events.json`. Read the local log from the editor dock. The mock and debug log are inactive in release exports and Poki-feature exports. The demo has no dependency on the SDK in native mode.

## Troubleshooting

- If the game works but no SDK events are observed, check the selected preset and the generated `index.html`. Use the Inspector to test platform behavior. A plain desktop run intentionally has no SDK.
- If WebAssembly or WebGL fails, make sure that the entire export folder is served over HTTP(S) and the standard export template is used.
- If sound is initially silent, interact with the canvas. Browsers restrict autoplay.
- If the first ad is not displayed, that may be the expected outcome. An opportunity is not an impression. The wrapper does not manage ad frequency.
- Browsers may restrict persistent storage in private mode or inside framed sites. Test the final hosting arrangements before shipping.

See [integration notes](docs/INTEGRATION.md), [Poki HTML5 SDK](https://developers.poki.com/guide/sdk-html5), [event order](https://developers.poki.com/guide/sdk-overview) and [external resources policy](https://developers.poki.com/guide/external-resources-policy).
