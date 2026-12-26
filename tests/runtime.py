"""Two bar widgets on a private runtime directory and a fake Pods socket."""

import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
KIT = Path(os.environ.get("FOAMY_KIT", ROOT.parent / "foamy-kit"))
sys.path.insert(0, str(KIT / "preview"))
import harness
import hostenv

OUTPUTS = """context.properties = { core.daemon = true core.name = pipewire-0 }
context.spa-libs = { support.* = support/libspa-support }
context.modules = [
 { name = libpipewire-module-protocol-native }
 { name = libpipewire-module-spa-node-factory }
 { name = libpipewire-module-metadata }
 { name = libpipewire-module-access args = { access.socket = { pipewire-0 = unrestricted } } }
]
context.objects = [
 { factory = spa-node-factory args = { factory.name = support.null-audio-sink
     media.class = Audio/Sink node.name = alsa_output.speakers node.description = "Speakers" } }
 { factory = spa-node-factory args = { factory.name = support.null-audio-sink
     media.class = Audio/Sink node.name = alsa_output.monitor node.description = "Monitor" } }
 { factory = spa-node-factory args = { factory.name = support.null-audio-sink
     media.class = Audio/Sink node.name = bluez_output.00_11_22_33_44_55.1 node.description = "Sam’s AirPods" } }
 { factory = metadata args = { metadata.name = default metadata.values = [
    { key = default.configured.audio.sink type = "Spa:String:JSON" value = { "name": "alsa_output.speakers" } }
 ] } }
]
"""

SHELL = """
import QtQuick
import Quickshell
import "harness"
import "plugin/tests" as PodsTests

ShellRoot {
  MockBar { id: mock; moduleName: "foamy.pods" }
  FoamyWait { id: steps }
  FloatingWindow {
    implicitWidth: 1280
    implicitHeight: 900
    ScreenSim {}
    PodsTests.Scenario {
      bar: mock
      waiter: steps
      socketPath: Quickshell.env("XDG_RUNTIME_DIR") + "/pods.sock"
    }
  }
}
"""


def add_output(env, name, description):
    subprocess.run(
        [
            "/usr/bin/pw-cli",
            "create-node",
            "spa-node-factory",
            "{ factory.name=support.null-audio-sink media.class=Audio/Sink object.linger=true "
            f'node.name={name} node.description="{description}" }}',
        ],
        env=env,
        check=True,
        timeout=2,
    )


with harness.Run(harness.test_host(), SHELL, plugin=ROOT) as run:
    config = run.base / "outputs.conf"
    config.write_text(OUTPUTS)
    socket = Path(run.env["XDG_RUNTIME_DIR"]) / "pipewire-0"
    run.env["PIPEWIRE_REMOTE"] = str(socket)
    env = {key: run.env[key] for key in ("HOME", "XDG_RUNTIME_DIR", "PIPEWIRE_RUNTIME_DIR")}
    env["PIPEWIRE_CONFIG_DIR"] = str(run.base)
    with hostenv.ProcessGroup(["/usr/bin/pipewire", "-c", config.name], env=env) as server:
        if not harness.wait_for(socket.is_socket, 5, stop=lambda: server.exit_status() is not None):
            raise SystemExit("Private PipeWire did not start")
        run.start()
        if run.wait_for_log("FOAMY RESTORE DOCK", timeout=10):
            subprocess.run(
                [
                    "/usr/bin/pw-metadata",
                    "-n",
                    "default",
                    "0",
                    "default.configured.audio.sink",
                    '{"name":"alsa_output.dock"}',
                    "Spa:String:JSON",
                ],
                env=run.env,
                check=True,
                timeout=2,
            )
            add_output(run.env, "alsa_output.dock", "Dock")
        if run.wait_for_log("FOAMY ADD OUTPUT", timeout=10):
            add_output(run.env, "bluez_output.00_11_22_33_44_66.1", "Sam’s AirPods")
            run.wait(timeout=10)
        run.stop()
    if "FOAMY DONE" not in run.log or run.failures() or "Binding loop" in run.log or "Error:" in run.log:
        print(run.log[-4000:])
        raise SystemExit(1)
    print("PASS Foamy Pods offscreen on Omarchy", run.host_name)
