pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Services.Pipewire
import "kit"
import "Model.js" as Model
import "Protocol.js" as Protocol

QtObject {
  id: service

  enum Phase {
    Idle,
    Connecting,
    Subscribing,
    Ready,
    Writing,
    Unavailable
  }

  readonly property string scope: "foamy.pods"
  readonly property bool wanted: FoamyShared.memberCount(scope) > 0
  readonly property bool panelOpen: FoamyShared.demandCount(scope) > 0
  readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || ""
  readonly property bool failed: phase === PodsService.Unavailable
  readonly property bool busy: phase === PodsService.Writing
  readonly property string message: phase === PodsService.Connecting || phase === PodsService.Subscribing ? "Connecting to Pods…" : settingMessage || problem
  property int phase: PodsService.Idle
  property var device: null
  property string problem: ""
  property string settingMessage: ""
  property Socket channel: null
  property var pending: null
  property int serial: 0
  property int attempts: 0
  property string tail: ""

  // A fresh object per attempt keeps late callbacks from an old session
  // out of the next one. Destruction is deferred past Socket's error signal.
  readonly property Component factory: Component {
    Socket {
      id: link
      path: service.runtime + "/pods.sock"
      onConnectionStateChanged: {
        if (service.channel !== link)
          return
        if (connected)
          service.subscribe()
        else
          service.fail("Cannot reach Pods. Check that podsd.service is running.")
      }
      onError: if (service.channel === link)
        service.fail("Cannot reach Pods. Check that podsd.service is running.")
      parser: SplitParser {
        splitMarker: ""
        onRead: data => {
          if (service.channel === link)
            service.read(data)
        }
      }
    }
  }

  readonly property Timer deadline: Timer {
    interval: 3000
    onTriggered: service.fail("Pods did not respond in time.")
  }
  // A subscription can be silent indefinitely. Allow a brief startup race
  // or service restart, but don't loop if the socket keeps disappearing.
  readonly property Timer reconnect: Timer {
    onTriggered: service.start()
  }
  readonly property Timer stable: Timer {
    interval: 30000
    onTriggered: service.attempts = 0
  }
  // Pods may lose its subscription while the Bluetooth link stays up.
  // Track each pairing until BlueZ reports it disconnected.
  enum Routing {
    Startup,
    Offline,
    AwaitingAddress,
    PreserveOutput,
    Following
  }

  property int routing: PodsService.Startup
  property var bluetoothDevices: Bluetooth.devices.values
  property var handledAddresses: []
  property var requestedOutput: null
  readonly property var connectedAddresses: bluetoothDevices.filter(d => d?.connected && d.paired).map(d => d.address)
  readonly property string outputAddress: Model.pairedAddress(bluetoothDevices, device?.outputName)
  readonly property var preferredOutput: Pipewire.preferredDefaultAudioSink
  readonly property var candidate: {
    if (routing !== PodsService.Following || !Pipewire.ready || !outputAddress || handledAddresses.includes(outputAddress))
      return null
    return Model.bluetoothOutput(Pipewire.nodes.values, outputAddress)
  }
  onOutputAddressChanged: if (outputAddress) {
    if (routing === PodsService.PreserveOutput && !handledAddresses.includes(outputAddress))
      handledAddresses = handledAddresses.concat(outputAddress)
    routing = PodsService.Following
  }
  // Quickshell resolves a saved preference before adding its node to the
  // model. Only a switch to an existing output is a new choice.
  onPreferredOutputChanged: {
    if (!wanted || !preferredOutput || !Pipewire.ready || !Pipewire.nodes.values.includes(preferredOutput))
      return
    const requested = requestedOutput
    requestedOutput = null
    if (preferredOutput === requested)
      return
    if (routing === PodsService.AwaitingAddress)
      routing = PodsService.PreserveOutput
    handledAddresses = connectedAddresses
  }
  onConnectedAddressesChanged: if (handledAddresses.length)
    handledAddresses = handledAddresses.filter(address => connectedAddresses.includes(address))
  onCandidateChanged: if (candidate)
    Qt.callLater(selectOutput)

  function selectOutput() {
    // Recheck after queued disconnects or a manual change in the same turn.
    if (!candidate)
      return
    const sink = candidate
    handledAddresses = handledAddresses.concat(outputAddress)
    requestedOutput = sink === preferredOutput ? null : sink
    if (requestedOutput)
      Pipewire.preferredDefaultAudioSink = sink
  }
  onWantedChanged: {
    if (wanted)
      start()
    else
      stop()
  }
  onPanelOpenChanged: if (!panelOpen)
    dismissSetting()

  function dismissSetting() {
    settingMessage = ""
    // The reply must settle the write even if its popup has gone away.
    if (busy && pending)
      pending.dismissed = true
  }

  function start() {
    if (!wanted || channel || !(phase === PodsService.Idle || failed))
      throw new Error("Invalid Pods connection attempt")
    reconnect.stop()
    phase = PodsService.Connecting
    problem = ""
    if (!runtime.startsWith("/") || runtime.length > 96) {
      fail("Pods needs a valid runtime directory.", false)
      return
    }
    channel = factory.createObject(service)
    if (!channel) {
      fail("Could not open the Pods socket.", false)
      return
    }
    deadline.restart()
    channel.connected = true
  }
  function release() {
    deadline.stop()
    stable.stop()
    reconnect.stop()
    const old = channel
    channel = null
    pending = null
    tail = ""
    device = null
    if (old)
      old.destroy()
  }
  function stop() {
    release()
    requestedOutput = null
    routing = PodsService.Startup
    phase = PodsService.Idle
    attempts = 0
    problem = ""
    settingMessage = ""
  }
  function fail(reason, transient = true) {
    const interrupted = busy && !pending.dismissed && panelOpen
    // Refusals belong to the old connection. A fresh subscription cannot
    // confirm a lost write, so keep that notice through reconnect attempts.
    if (phase === PodsService.Ready || busy)
      settingMessage = interrupted ? "Lost contact with Pods. Check the setting after reconnecting." : ""
    release()
    phase = PodsService.Unavailable
    problem = reason
    if (transient && attempts < 3 && wanted) {
      reconnect.interval = 1000 * Math.pow(2, attempts++)
      reconnect.start()
    }
  }
  function retry() {
    if (wanted && failed) {
      attempts = 0
      start()
    }
  }
  function subscribe() {
    if (phase !== PodsService.Connecting)
      throw new Error("Unexpected Pods connection")
    phase = PodsService.Subscribing
    send({
      op: "subscribe"
    })
  }
  function setOption(key, value) {
    if (phase !== PodsService.Ready || !Model.allows(device, key, value))
      return false
    settingMessage = ""
    phase = PodsService.Writing
    send({
      op: "set",
      key: key,
      value: value
    })
    return true
  }
  function send(request) {
    if (pending || !channel || !channel.connected)
      throw new Error("Invalid Pods request")
    request.v = 1
    request.id = ++serial
    pending = {
      op: request.op,
      id: request.id,
      dismissed: false
    }
    deadline.restart()
    const link = channel
    link.write(JSON.stringify(request) + "\n")
    if (channel === link)
      link.flush()
  }
  function read(chunk) {
    const batch = Protocol.frame(tail, chunk)
    if (!batch) {
      fail("Pods sent too much data.", false)
      return
    }
    tail = batch.tail
    for (const line of batch.lines) {
      const reply = Protocol.decode(line, pending)
      if (!reply || !applyReply(reply)) {
        fail("Cannot read this version of Pods.", false)
        return
      }
    }

    // A chunk can finish one event and start another. Only a new event
    // gets a fresh deadline, and events cannot extend a pending request.
    if (!pending) {
      if (!tail)
        deadline.stop()
      else if (batch.lines.length || !deadline.running)
        deadline.restart()
    }
  }
  function applyReply(reply) {
    if (!reply.error && !reply.accepted) {
      const next = Model.parse(reply.state)
      if (!next)
        return false
      if (device && device.connected !== next.connected)
        dismissSetting()
      if (!next.connected)
        routing = PodsService.Offline
      else if (routing === PodsService.Startup)
        routing = PodsService.PreserveOutput
      else if (routing === PodsService.Offline || (!device && routing === PodsService.Following))
        routing = PodsService.AwaitingAddress
      device = next
    }
    if (reply.event)
      return true
    if (phase === PodsService.Subscribing) {
      if (reply.error)
        return false
      stable.start()
    } else if (busy) {
      if (panelOpen && !pending.dismissed)
        settingMessage = reply.error || ""
    } else {
      throw new Error("Unexpected Pods reply")
    }
    deadline.stop()
    pending = null
    phase = PodsService.Ready
    return true
  }
}
