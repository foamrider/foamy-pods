"""Two bar widgets on a private runtime directory and a fake Pods socket."""

import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
KIT = Path(os.environ.get("FOAMY_KIT", ROOT.parent / "foamy-kit"))
sys.path.insert(0, str(KIT / "preview"))
import harness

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

with harness.Run(harness.test_host(), SHELL, plugin=ROOT) as run:
    run.run(timeout=15)
    if not run.ok or "Binding loop" in run.log or "Error:" in run.log:
        print(run.log[-4000:])
        raise SystemExit(1)
    print("PASS Foamy Pods offscreen on Omarchy", run.host_name)
