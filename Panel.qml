pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "kit"
import "kit/FoamyText.js" as FoamyText
import "Model.js" as Model

Panel {
  id: root
  moduleName: "foamy.pods"
  ipcTarget: moduleName
  manageIpc: false

  readonly property var popup: card
  readonly property var barStyle: Style.bar
  readonly property var device: PodsService.device
  readonly property bool low: device !== null && device.low
  readonly property bool offline: device !== null && !device.connected
  readonly property bool hasLevel: device !== null && device.lowest !== null
  readonly property bool showLevel: !button.vertical && hasLevel && (low || prefs.value("showBattery"))
  readonly property color ink: low || PodsService.failed ? Commons.Color.urgent : barForeground
  property bool audioError: false
  property int popupGeneration: 0

  visible: opened || !offline || !prefs.value("hideWhenDisconnected")
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  FoamyMember {
    id: member
    scope: PodsService.scope
    demanding: root.opened
  }
  FoamyIpc {
    target: root.moduleName
    enabled: member.isLeader
    function open(): void {
      root.open()
    }
    function close(): void {
      root.close()
    }
    function toggle(): void {
      root.toggle()
    }
    function settings(): void {
      page.show()
    }
  }
  FoamySettingsState {
    id: page
    panel: root
  }
  FoamyPrefsQueue {
    id: prefs
    bar: root.bar
    moduleName: root.moduleName
    settings: root.settings
    fields: Model.fields
  }

  FoamyPeerIpc {
    id: peer
    limit: 1
  }
  Connections {
    target: PodsService
    function onFailedChanged() {
      root.audioError = false
    }
    function onSettingMessageChanged() {
      if (PodsService.settingMessage)
        root.audioError = false
    }
  }
  function openAudio() {
    if (peer.running)
      return
    const generation = popupGeneration
    // The shell routes summon to the open or focused monitor.
    peer.call("shell", "summon", ["foamy.audio", "{}"], function (ok, output) {
      if (!root || !root.opened || root.popupGeneration !== generation)
        return
      if (ok && output === "ok")
        root.close()
      else
        root.audioError = !!root.device
    })
  }
  onOpenedChanged: {
    popupGeneration++
    audioError = false
  }

  function tooltip() {
    if (!device)
      return FoamyI18n.t(PodsService.message)
    const lines = [device.title, FoamyI18n.t(device.connection)]
    for (const cell of device.batteries) {
      if (cell.level !== null)
        lines.push(FoamyI18n.t("%1 · %2%", [FoamyI18n.t(cell.label), cell.level]))
    }
    if (device.modeLabel)
      lines.push(FoamyI18n.t(device.modeLabel))
    return lines.join("\n")
  }
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    dimmed: root.offline
    fixedWidth: vertical ? -1 : Math.max(root.barStyle.iconSlot, mark.implicitWidth + root.barStyle.iconSlot - root.barStyle.iconCanvas)
    fixedHeight: vertical ? root.barStyle.iconSlot : -1
    tooltipText: FoamyText.tooltip(root.tooltip())
    onPressed: function (button) {
      if (button === Qt.RightButton)
        page.show()
      else
        root.toggle()
    }

    Row {
      id: mark
      scale: button.pressScale
      anchors.centerIn: parent
      spacing: FoamyStyle.gapSmall
      Item {
        width: root.barStyle.iconCanvas
        height: width
        FoamyIcon {
          anchors.centerIn: parent
          name: root.device && root.device.kind === "max" ? "headphones" : "earbuds"
          width: Math.round((root.barStyle.iconSize + root.barStyle.iconCanvas) / 2)
          height: width
          color: root.ink
        }
      }
      Text {
        visible: root.showLevel
        anchors.verticalCenter: parent.verticalCenter
        text: root.hasLevel ? FoamyI18n.t("%1%", root.device.lowest) : ""
        textFormat: Text.PlainText
        color: root.ink
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
      }
    }
  }

  FoamyPopup {
    id: card
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    body: Component {
      PodsView {
        device: root.device
        shown: root.opened
        message: root.audioError && root.device ? "Foamy Audio is unavailable." : PodsService.message
        failed: PodsService.failed
        busy: PodsService.busy
        editing: page.editing
        queue: prefs
        onCloseRequested: root.close()
        onTabRequested: direction => root.switchPanel(direction)
        onSettingsRequested: page.show()
        onBack: page.hide()
        onAudioRequested: root.openAudio()
        onRetryRequested: {
          root.audioError = false
          PodsService.retry()
        }
        onWriteRequested: (key, value) => {
          root.audioError = false
          PodsService.setOption(key, value)
        }
      }
    }
  }
}
