# Foamy Pods

AirPods batteries and controls in the Omarchy bar. The panel uses one
[Superwhisper Pods](https://github.com/superultrainc/pods) connection across
all monitors. It shows the controls your AirPods report.

![Foamy Pods with simulated AirPods Pro 3](preview.png)

## Install

Requires Omarchy 4.6 and the `podsd.service` user service. The Omarchy
package `pods` provides the service and its own widget. Foamy Pods talks
directly to [protocol 1](https://github.com/superultrainc/pods/blob/v1.0.8/docs/protocol-1.md)
on `$XDG_RUNTIME_DIR/pods.sock`. It does not install packages or change
Bluetooth configuration.

1. Install `pods` separately with `omarchy pkg add pods`. Check that
   `pods status` returns a snapshot. The service can make the AirPods the
   default microphone when its input appears.
2. Install Foamy Pods and enable it on the bar.

   ```sh
   omarchy plugin add https://github.com/foamrider/foamy-pods.git --enable
   ```

3. To hide the upstream widget, disable `superwhisper.pods` if enabled.
   Keep the service running. Pair or connect the AirPods in Bluetooth.

## Use

- Click to open the panel. Right-click or press **S** for bar settings.
  By default the widget hides when disconnected. Run
  `omarchy-shell foamy.pods settings` to change that while disconnected.
- Use arrows or **H J K L** to move, **Enter** or **Space** to select,
  **Esc** to go back or close, and **Tab** to switch panels. In Adaptive
  mode, use left and right on the slider to adjust the level.
- When AirPods connect, Foamy Pods matches their name to one paired
  Bluetooth device and selects its output by address. If two paired devices
  share that name, choose the output manually. A manual choice lasts until
  the next connection, including when the bar reloads.
- The speaker opens Foamy Audio for output and input selection. The
  microphone preference in Foamy Pods changes the service's capture policy.
  **Always** keeps the uplink active while worn. **Off** removes the input.
- A dash means no reading. The case level may be the last reported value.
  Nearby readings while disconnected depend on the adapter and
  [advertisement monitoring](https://github.com/superultrainc/pods#bluez-experimental-features).
- If the service stops, the widget retries three times. Press **R** to
  retry manually. Check the selected setting after a lost connection.
  Foamy Pods never replays a write.

## Remove

```sh
omarchy plugin remove foamy.pods
```

After confirmation, Omarchy deletes the copy it installed with
`omarchy plugin add`. For a linked checkout, it removes only the link.
The `pods` package, `podsd.service` and Bluetooth pairings stay in place.

If you disabled the original widget, you can restore it with
`omarchy plugin enable superwhisper.pods`.

## Development

To use a local checkout instead of `omarchy plugin add`, run these commands
from the repository root.

```sh
omarchy plugin validate .
mkdir -p "$HOME/.config/omarchy/plugins"
ln -sT "$PWD" "$HOME/.config/omarchy/plugins/foamy.pods"
omarchy-shell shell rescanPlugins
omarchy plugin enable foamy.pods --section right
```

Run `tests/validate.sh` with foamy-kit beside this checkout or set
`FOAMY_KIT`. The offscreen test uses a private runtime directory and fake
Pods socket with a private PipeWire server. It needs no Bluetooth hardware
or running Pods service.
