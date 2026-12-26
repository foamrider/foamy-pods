pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".." as Pods
import "../preview/Fixture.js" as Fixture
import "../kit"

Item {
  id: scenario

  required property QtObject bar
  required property var waiter
  required property string socketPath
  readonly property var service: Pods.PodsService
  readonly property var panel: panels.count ? panels.itemAt(0) : null
  readonly property var view: panel ? panel.popup.bodyItem : null
  property var client: null
  property int subscriptions: 0
  property var requests: []
  property var dataSet: Fixture.sample("pro")
  property bool audioOpened: false
  property bool rejectAudio: false
  readonly property var speakers: Pipewire.nodes.values.find(node => node.name === "alsa_output.speakers")
  readonly property var monitor: Pipewire.nodes.values.find(node => node.name === "alsa_output.monitor")

  TestEvent {
    id: keys
  }
  SignalSpy {
    id: deadlines
    target: scenario.service.deadline
    signalName: "runningChanged"
  }
  FoamyIpc {
    target: "shell"
    function summon(plugin: string, payload: string): string {
      scenario.audioOpened = plugin === "foamy.audio" && payload === "{}"
      return scenario.audioOpened && !scenario.rejectAudio ? "ok" : "unknown"
    }
  }
  Repeater {
    id: panels
    model: 0
    Pods.Panel {
      bar: scenario.bar
    }
  }

  SocketServer {
    id: daemon
    path: scenario.socketPath
    active: false
    handler: Socket {
      id: link
      parser: SplitParser {
        onRead: line => scenario.request(link, JSON.parse(line))
      }
    }
  }
  function request(socket, req) {
    check(req.v === 1 && Number.isInteger(req.id), "protocol version and numeric id")
    if (req.op === "subscribe") {
      subscriptions++
      client = socket
      socket.write(JSON.stringify({
        id: req.id,
        ok: true,
        state: dataSet
      }) + "\n")
      socket.flush()
    } else {
      check(req.op === "set" && socket === client, "settings use the subscription")
      requests.push(req)
    }
  }
  function check(ok, label) {
    if (!ok)
      console.log("FOAMY FAIL " + label)
  }
  function until(condition, label, next) {
    waiter.waitFor(condition, 2500, ok => {
      if (ok)
        next()
      else
        Qt.quit()
    }, label)
  }
  function stateEvent() {
    return JSON.stringify({
      event: "state",
      state: dataSet
    }) + "\n"
  }
  function publish() {
    client.write(stateEvent())
    client.flush()
  }
  function moveTo(key) {
    const direction = view.stops.indexOf(view.cursorKey) > view.stops.indexOf(key) ? Qt.Key_Up : Qt.Key_Down
    for (let step = 0; step <= view.stops.length && view.cursorKey !== key; step++)
      keys.keyClick(direction, Qt.NoModifier, -1)
    check(view.cursorKey === key, "keyboard reaches " + key)
  }
  function choose(key) {
    moveTo(key)
    keys.keyClick(Qt.Key_Return, Qt.NoModifier, -1)
  }
  Component.onCompleted: {
    dataSet.device_name = "<img src='file:///untrusted'>"
    until(() => speakers && Pipewire.preferredDefaultAudioSink === speakers, "private speaker output", start)
  }
  function paired(address, name = "Sam’s AirPods") {
    return {
      deviceName: name,
      address: address,
      paired: true,
      connected: true
    }
  }
  function start() {
    service.bluetoothDevices = [paired("00:11:22:33:44:55", dataSet.device_name)]
    panels.model = 2
    until(() => service.failed, "missing daemon reported", () => {
      check(panel.visible && !panel.device, "missing service leaves a way to retry")
      missingDaemon(0)
    })
  }
  function missingDaemon(attempt) {
    if (attempt < 3) {
      check(service.reconnect.running && service.reconnect.interval === [1000, 2000, 4000][attempt], "retry delay")
      service.reconnect.triggered()
      until(() => service.failed, "failed retry", () => missingDaemon(attempt + 1))
      return
    }
    check(!service.reconnect.running, "automatic retries stop after three attempts")
    daemon.active = true
    until(() => daemon.active, "fake server started", () => {
      service.retry()
      until(() => panel.device && panels.itemAt(1).device, "both bars get state", open)
    })
  }

  function open() {
    check(!view && subscriptions === 1, "one stream and lazy content")
    check(panel.tooltip().includes("AirPods Pro 3") && !panel.tooltip().includes("<"), "safe tooltip")
    panel.open()
    until(() => view && view.activeFocus && view.adaptive, "adaptive controls take focus", narrow)
  }
  function narrow() {
    panel.popup.contentWidth = 278
    panel.popup.maxHeight = 120
    until(() => view.width <= 278 && view.height <= 120, "constrained popup", () => {
      moveTo("noise/adaptive")
      const tile = view.stopItem(view.cursorKey)
      until(() => {
        const top = tile.mapToItem(view, 0, 0).y
        return tile.height > 0 && top >= 0 && top + tile.height <= view.height
      }, "the last listening mode scrolls fully into view", hoverLevel)
    })
  }
  function hoverLevel() {
    moveTo("level")
    const level = view.stopItem("level")
    const track = level.children.find(child => child.objectName === "adaptive_level")
    const mode = view.stopItem("noise/adaptive")
    until(() => track.mapToItem(view, 0, track.height).y <= view.height, "slider visible", () => {
      const x = Math.floor(track.width / 2)
      const y = Math.floor(track.height / 2)
      keys.mouseMove(track, x, y, -1, Qt.NoButton, Qt.NoModifier)
      until(() => !mode.byKeys, "pointer takes the slider", () => {
        moveTo("noise/adaptive")
        const scroll = view.children.find(child => child instanceof Flickable)
        scroll.contentY += 2
        keys.mouseMove(track, x, y + 2, -1, Qt.NoButton, Qt.NoModifier)
        check(mode.hasCursor && mode.byKeys, "scrolling under a still pointer retains keyboard selection")
        keys.mouseMove(track, x + 3, y + 2, -1, Qt.NoButton, Qt.NoModifier)
        check(view.cursorKey === "level" && !mode.byKeys, "real pointer movement selects the slider")
        keys.mouseMove(track, x, -2, -1, Qt.NoButton, Qt.NoModifier)
        moveTo("noise/adaptive")
        scroll.contentY += 4
        keys.mouseMove(track, x, 2, -1, Qt.NoButton, Qt.NoModifier)
        check(mode.hasCursor && mode.byKeys, "a slider entering under a still pointer retains keyboard selection")
        keys.mouseMove(track, x + 3, 2, -1, Qt.NoButton, Qt.NoModifier)
        check(view.cursorKey === "level" && !mode.byKeys, "movement after a stationary entry selects the slider")
        keys.mouseMove(view, 1, 1, -1, Qt.NoButton, Qt.NoModifier)
        changeMode()
      })
    })
  }
  function changeMode() {
    choose("noise/anc")
    check(service.busy && !service.setOption("noise", "off"), "only one write in flight")
    until(() => requests.length > 0, "listening request", () => {
      const req = requests[0]
      check(req.key === "noise" && req.value === "anc", "noise setting")
      dataSet.noise_mode = 1
      publish()
      until(() => !view.adaptive, "device event hides adaptive slider", () => {
        check(view.cursorKey === "", "a layout change cannot retarget Enter")
        check(service.busy, "an event cannot settle a write")
        client.write(JSON.stringify({
          id: req.id,
          ok: true,
          result: "sent"
        }) + "\n")
        client.flush()
        until(() => !service.busy, "write acknowledged", refuse)
      })
    })
  }
  function refuseRequest(req) {
    client.write(JSON.stringify({
      id: req.id,
      ok: false,
      error: {
        code: "not_supported",
        message: "<img src='file:///untrusted'>"
      }
    }) + "\n")
    client.flush()
  }
  function refuse() {
    choose("conversation")
    until(() => requests.length === 2, "second write", () => {
      const req = requests[1]
      check(req.key === "conversational_awareness" && req.value === "false", "conversation switch")
      rejectAudio = true
      view.audioRequested()
      until(() => view.message === "Foamy Audio is unavailable.", "Audio failure during write", () => {
        refuseRequest(req)
        until(() => !service.busy && view.message, "visible refusal", disconnect)
      })
    })
  }
  function disconnect() {
    check(view.device.conversation && view.message === "This setting is unavailable on these AirPods.", "a new refusal shows safe text over an earlier Audio failure")
    view.audioRequested()
    until(() => panel.audioError, "Audio error received after refusal", () => {
      check(view.message === "Foamy Audio is unavailable.", "a new Audio failure replaces a refusal")
      rejectAudio = false
      audioOpened = false
      reopen()
    })
  }
  function reopen() {
    panel.close()
    panel.open()
    check(!view.message, "a previous refusal does not survive reopening")
    dataSet = Fixture.sample("disconnected")
    publish()
    until(() => !view.connected, "Bluetooth disconnect", () => {
      check(panel.visible && !panels.itemAt(1).visible, "only the open panel remains visible")
      check(!view.stops.includes("conversation"), "no offline writes")
      dataSet = Fixture.sample("basic")
      publish()
      until(() => panel.low && panel.showLevel, "low battery appears", connectOutput)
    })
  }
  function connectOutput() {
    service.bluetoothDevices = []
    check(Pipewire.preferredDefaultAudioSink === speakers, "the first connected snapshot preserves the current output")
    Pipewire.preferredDefaultAudioSink = monitor
    until(() => Pipewire.preferredDefaultAudioSink?.description === "Monitor", "manual override while connecting", () => {
      Pipewire.preferredDefaultAudioSink = speakers
      until(() => Pipewire.preferredDefaultAudioSink === speakers, "return to speakers", () => {
        service.bluetoothDevices = [paired("00:11:22:33:44:55")]
        dataSet.device_name = "Sam’s AirPods"
        publish()
        until(() => panel.device.outputName === dataSet.device_name, "late name after manual override", reconnectOutput)
      })
    })
  }
  function reconnectOutput() {
    dataSet = Fixture.sample("disconnected")
    publish()
    until(() => !view.connected, "disconnect after manual override", overrideBeforePods)
  }
  function overrideBeforePods() {
    check(Pipewire.preferredDefaultAudioSink === speakers, "switching away and back cancels automatic selection")
    service.bluetoothDevices = []
    service.bluetoothDevices = [paired("00:11:22:33:44:55")]
    Pipewire.preferredDefaultAudioSink = monitor
    until(() => Pipewire.preferredDefaultAudioSink === monitor, "manual switch before Pods reports the connection", () => {
      dataSet = Fixture.sample("basic")
      dataSet.device_name = "Sam’s AirPods"
      publish()
      until(() => view.connected, "late Pods connection", () => {
        check(Pipewire.preferredDefaultAudioSink === monitor, "a late Pods event respects the earlier manual choice")
        dataSet = Fixture.sample("disconnected")
        publish()
        until(() => !view.connected, "disconnect before delayed output", selectOutput)
      })
    })
  }
  function selectOutput() {
    service.bluetoothDevices = [paired("00:11:22:33:44:66")]
    dataSet = Fixture.sample("basic")
    dataSet.device_name = "Sam’s AirPods"
    publish()
    until(() => view.connected, "connected before the new output", delayedOutput)
  }
  function delayedOutput() {
    check(Pipewire.preferredDefaultAudioSink === monitor, "the old Bluetooth output with the same name stays unused")
    Pipewire.preferredDefaultAudioSink = null
    until(() => !Pipewire.preferredDefaultAudioSink, "previous output unavailable", () => {
      console.log("FOAMY RESTORE DOCK")
      until(() => Pipewire.preferredDefaultAudioSink?.name === "alsa_output.dock", "saved output reappears", addOutput)
    })
  }
  function addOutput() {
    console.log("FOAMY ADD OUTPUT")
    until(() => Pipewire.preferredDefaultAudioSink?.name === "bluez_output.00_11_22_33_44_66.1", "select the late output without a Pods update", () => {
      Pipewire.preferredDefaultAudioSink = speakers
      until(() => Pipewire.preferredDefaultAudioSink === speakers, "manual output change", () => {
        dataSet.left.level = 45
        publish()
        until(() => !panel.low, "battery update after switching away", missingAudio)
      })
    })
  }
  function missingAudio() {
    check(Pipewire.preferredDefaultAudioSink === speakers, "battery events preserve a manual output change")
    rejectAudio = true
    view.audioRequested()
    until(() => view.message === "Foamy Audio is unavailable.", "missing audio panel", corrupt)
  }
  function corrupt() {
    rejectAudio = false
    audioOpened = false
    check(!view.stops.includes("noise/anc"), "no noise control on plain AirPods 4")
    client.write("x".repeat(65537))
    client.flush()
    until(() => view.failed, "oversized frame rejected before newline", () => {
      check(!panel.device && !service.busy, "no stale device or pending request")
      check(view.message === "Pods sent too much data.", "show the service failure after Audio fails")
      reconnectBluetooth()
      Pipewire.preferredDefaultAudioSink = monitor
      until(() => Pipewire.preferredDefaultAudioSink === monitor, "manual choice during daemon outage", retryOffline)
    })
  }
  function retryOffline() {
    const connected = dataSet
    dataSet = Fixture.sample("disconnected")
    keys.keyClick(Qt.Key_R, Qt.NoModifier, -1)
    until(() => panel.device && subscriptions === 2, "retry resubscribed", () => {
      dataSet = connected
      publish()
      until(() => view.connected, "connection after retry", stall)
    })
  }
  function stall() {
    check(Pipewire.preferredDefaultAudioSink === monitor, "a choice during restart survives a late Pods connection")
    check(!view.message, "a successful retry clears the previous error")
    choose("ear_detection/both")
    until(() => requests.length === 3, "pause setting sent", () => {
      check(requests[2].value === "both", "pause when both out")
      service.deadline.triggered()
      check(view.failed && !service.busy, "stalled change times out")
      service.retry()
      until(() => panel.device && subscriptions === 3, "fresh state after lost reply", audio)
    })
  }
  function audio() {
    check(requests.length === 3 && view.device.ear === "one", "never replay a timed-out change")
    check(view.message === "Lost contact with Pods. Check the setting after reconnecting.", "show a lost write after recovery")
    keys.keyClick(Qt.Key_S, Qt.NoModifier, -1)
    until(() => view.editing, "settings shortcut", () => {
      keys.keyClick(Qt.Key_Escape, Qt.NoModifier, -1)
      until(() => !view.editing, "back to controls", summonAudio)
    })
  }
  function summonAudio() {
    view.audioRequested()
    panel.close()
    panel.open()
    Qt.callLater(() => {
      check(audioOpened && panel.opened, "late Audio reply leaves a reopened panel alone")
      audioOpened = false
      view.audioRequested()
      until(() => audioOpened && !panel.opened, "Foamy Audio handoff", () => {
        until(() => !panel.popup.visible, "popup closed", partial)
      })
    })
  }
  function partial() {
    check(!service.deadline.running, "a quiet subscription has no deadline")
    client.write("{")
    client.flush()
    until(() => service.tail === "{", "partial update", () => {
      check(service.deadline.running, "a partial update must finish")
      deadlines.clear()
      service.read('"event":"state",')
      check(deadlines.count === 0, "fragments cannot extend the current deadline")
      service.read('"state":' + JSON.stringify(dataSet) + '}\n{')
      check(deadlines.count > 0 && service.deadline.running, "a new partial event gets its own deadline")
      service.deadline.triggered()
      check(!panel.device && service.failed, "an unfinished update clears stale readings")
      service.retry()
      until(() => panel.device && subscriptions === 4, "fresh state after a partial update", serverClose)
    })
  }
  function serverClose() {
    panel.open()
    check(service.setOption("ear_detection", "both"), "start change before daemon restart")
    until(() => requests.length === 4, "change before restart", () => {
      refuseRequest(requests[3])
      until(() => !service.busy && view && view.message, "refusal before restart", restartDaemon)
    })
  }
  function restartDaemon() {
    rejectAudio = true
    view.audioRequested()
    until(() => view.message === "Foamy Audio is unavailable.", "missing Audio before daemon restart", dropPeer)
  }
  function dropPeer() {
    rejectAudio = false
    client.connected = false
    until(() => service.failed, "daemon disconnect reported", () => {
      check(!panel.device && service.reconnect.running && service.reconnect.interval === 1000, "daemon disconnect clears state and schedules a retry")
      service.reconnect.triggered()
      until(() => panel.device && subscriptions === 5, "a daemon restart restores the subscription", lateRefusal)
    })
  }
  function lateRefusal() {
    check(Pipewire.preferredDefaultAudioSink === monitor, "daemon restart preserves a manual output change")
    check(!view.message, "a daemon restart clears old refusal and Audio errors")
    check(service.setOption("ear_detection", "both"), "start change before closing")
    until(() => requests.length === 5, "change pending", () => {
      panel.close()
      panel.open()
      refuseRequest(requests[4])
      until(() => !service.busy && view, "late refusal settles", () => {
        check(!view.message && view.device.ear === "one", "a late refusal leaves a reopened panel alone")
        dismissTimeout()
      })
    })
  }
  function dismissTimeout(closeFirst = false) {
    const count = requests.length
    const before = subscriptions
    check(service.setOption("ear_detection", "both"), "start change before timeout")
    until(() => requests.length === count + 1, "write before timeout", () => {
      if (!closeFirst) {
        service.deadline.triggered()
        check(view.message === "Lost contact with Pods. Check the setting after reconnecting.", "report the lost write immediately")
      }
      panel.close()
      panel.open()
      if (closeFirst)
        service.deadline.triggered()
      check(view.failed && view.message === "Pods did not respond in time.", "reopening shows only the current connection failure")
      if (closeFirst)
        reconnectBluetooth()
      service.retry()
      until(() => panel.device && subscriptions === before + 1, "recover from dismissed write", () => {
        check(!view.message && requests.length === count + 1, "a dismissed write stays dismissed after reconnect")
        if (closeFirst)
          until(() => Pipewire.preferredDefaultAudioSink?.name === "bluez_output.00_11_22_33_44_66.1", "reconnect during daemon outage", reconnectSameDevice)
        else
          dismissTimeout(true)
      })
    })
  }
  function reconnectBluetooth() {
    service.bluetoothDevices = []
    service.bluetoothDevices = [paired("00:11:22:33:44:66")]
  }
  function reconnectSameDevice() {
    Pipewire.preferredDefaultAudioSink = monitor
    until(() => Pipewire.preferredDefaultAudioSink === monitor, "override before reconnect", disconnectPair)
  }
  function disconnectPair() {
    service.bluetoothDevices = []
    dataSet = Fixture.sample("disconnected")
    publish()
    until(() => !view.connected, "disconnect before reconnecting the same AirPods", () => {
      service.bluetoothDevices = [paired("00:11:22:33:44:66"), paired("00:11:22:33:44:55", "Other AirPods")]
      dataSet = Fixture.sample("basic")
      dataSet.device_name = "Sam’s AirPods"
      // Queue the old output disappearing just before PipeWire acknowledges the switch.
      service.read(stateEvent())
      Pipewire.preferredDefaultAudioSink = null
      until(() => Pipewire.preferredDefaultAudioSink?.name === "bluez_output.00_11_22_33_44_66.1", "reconnect expires the manual override", otherPair)
    })
  }
  function otherPair() {
    client.connected = false
    until(() => service.failed, "daemon stops before the second pair is reported", () => {
      service.bluetoothDevices = service.bluetoothDevices.slice(1)
      dataSet.device_name = "Other AirPods"
      service.retry()
      until(() => Pipewire.preferredDefaultAudioSink?.name === "bluez_output.00_11_22_33_44_55.1", "automatic output does not block another pair on recovery", recoverOtherPair)
    })
  }
  function recoverOtherPair() {
    client.connected = false
    until(() => service.failed, "daemon stops before switching pairs", () => {
      service.bluetoothDevices = []
      dataSet.device_name = "Sam’s AirPods"
      service.retry()
      until(() => panel.device?.connected, "new pair reported before its address", () => {
        Pipewire.preferredDefaultAudioSink = monitor
        until(() => Pipewire.preferredDefaultAudioSink === monitor, "manual choice after recovery", () => resolvePair(monitor, unresolvedPair))
      })
    })
  }
  function unresolvedPair() {
    service.bluetoothDevices = []
    dataSet = Fixture.sample("disconnected")
    publish()
    until(() => !view.connected, "disconnect before an unresolved connection", () => {
      dataSet = Fixture.sample("basic")
      dataSet.device_name = "Sam’s AirPods"
      publish()
      until(() => view.connected, "Pods connects before Bluetooth resolves", interruptPair)
    })
  }
  function interruptPair() {
    client.connected = false
    until(() => service.failed, "daemon stops before Bluetooth resolves", () => {
      Pipewire.preferredDefaultAudioSink = speakers
      until(() => Pipewire.preferredDefaultAudioSink === speakers, "manual choice while the address is unknown", () => {
        service.retry()
        until(() => panel.device?.connected, "connected snapshot after manual choice", () => resolvePair(speakers, unload))
      })
    })
  }
  function resolvePair(expected, next) {
    service.bluetoothDevices = [paired("00:11:22:33:44:66")]
    dataSet.left.level = 45
    publish()
    until(() => !panel.low, "update after late address", () => {
      check(Pipewire.preferredDefaultAudioSink === expected, "manual choice survives interruption before Bluetooth resolves")
      next()
    })
  }
  function unload() {
    panels.model = 0
    until(() => !client || !client.connected, "last bar closes socket", () => {
      console.log("FOAMY DONE")
      Qt.quit()
    })
  }
}
