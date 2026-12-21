pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Ui
import "kit"

PanelKeyCatcher {
  id: root

  required property var device
  property string message: ""
  property bool failed: false
  property bool busy: false
  property bool shown: true
  property bool editing: false
  property FoamyPrefsQueue queue: null
  signal settingsRequested
  signal back
  signal audioRequested
  signal retryRequested
  signal writeRequested(string key, string value)

  readonly property bool connected: !!device && device.connected
  readonly property bool batteries: !!device && (connected || device.hasReadings)
  readonly property bool adaptive: connected && device.mode === "adaptive"
  readonly property bool offersConversation: connected && device.conversation !== null
  readonly property bool offersOneBud: connected && device.oneBud !== null
  readonly property var stops: ["audio", "settings"].concat(failed ? ["retry"] : [], listening.stops, adaptive ? ["level"] : [], offersConversation ? ["conversation"] : [], offersOneBud ? ["single"] : [], pause.stops, microphone.stops)
  readonly property string cursorKey: stops[cursor.index] || ""

  implicitWidth: FoamyStyle.popupWidth
  implicitHeight: editing ? settingsPage.implicitHeight : content.implicitHeight
  blocked: editing
  onMessageChanged: if (shown && message)
    wheel.scrollTo(0, false)
  onEditingChanged: cursor.reset()
  onShownChanged: if (!shown) {
    cursor.reset()
    wheel.scrollTo(0, false)
  }
  onConnectedChanged: cursor.reset()
  // A stem press can insert or remove the slider under the cursor. Don't
  // let the next Enter reach a different setting.
  readonly property string layoutKey: stops.join(",")
  onLayoutKeyChanged: cursor.reset()
  onCursorKeyChanged: if (cursor.byKeys && cursorKey)
    wheel.ensureVisible(stopItem(cursorKey))

  function stopItem(key) {
    if (key === "audio" || key === "settings")
      return band
    if (key === "retry")
      return retryButton
    if (key === "level")
      return slider
    if (key === "conversation")
      return conversation
    if (key === "single")
      return single
    return listening.itemFor(key) || pause.itemFor(key) || microphone.itemFor(key)
  }
  function hover(key) {
    cursor.hover(stops.indexOf(key))
  }
  function activate(key) {
    if (key === "audio")
      audioRequested()
    else if (key === "settings")
      settingsRequested()
    else if (key === "retry")
      retryRequested()
    else if (key && !busy && key !== "level") {
      const item = stopItem(key)
      if (item && item.enabled)
        item.clicked()
    }
  }
  FoamyCursor {
    id: cursor
    count: root.stops.length
  }
  // Scrolling can bring a new control under a stationary pointer.
  HoverHandler {
    id: pointer
    property point atKey
  }
  onMoveRequested: (dx, dy) => {
    pointer.atKey = pointer.point.scenePosition
    if (cursorKey === "level" && dx)
      slider.stepBy(dx)
    else
      cursor.move(dy || dx)
  }
  onActivateRequested: activate(cursorKey)
  onTextKey: (text, modifiers) => {
    if (!cursor.plain(modifiers))
      return
    if (text === "s")
      settingsRequested()
    else if (text === "r" && failed)
      retryRequested()
  }

  FoamyWheelScroll {
    id: wheel
    target: scroll
  }
  Flickable {
    id: scroll
    anchors.fill: parent
    clip: true
    visible: !root.editing
    boundsBehavior: Flickable.StopAtBounds
    contentHeight: content.implicitHeight
    contentWidth: width

    Column {
      id: content
      width: scroll.width
      FoamyHeroBand {
        id: band
        width: parent.width
        iconName: "headphones"
        title: root.device ? root.device.title : "AirPods"
        meta: root.device ? FoamyI18n.t(root.device.connection) : ""
        settingsHasCursor: root.cursorKey === "settings"
        cursorByKeys: cursor.byKeys
        onSettingsHovered: hovered => {
          if (hovered)
            root.hover("settings")
        }
        onSettingsClicked: root.settingsRequested()
        trailing: [
          FoamyAction {
            iconName: "volume-2"
            tooltipText: FoamyI18n.t("Open Foamy Audio")
            hasCursor: root.cursorKey === "audio"
            cursorByKeys: cursor.byKeys
            onHoveredChanged: if (hovered)
              root.hover("audio")
            onClicked: root.audioRequested()
          }
        ]
        BatteryHero {
          visible: root.batteries
          Layout.fillWidth: true
          device: root.device
        }
      }

      Column {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(0, parent.width - 2 * FoamyStyle.padding)
        topPadding: FoamyStyle.sectionGap
        bottomPadding: FoamyStyle.padding
        spacing: FoamyStyle.sectionGap

        Text {
          visible: text !== ""
          width: parent.width
          horizontalAlignment: Text.AlignLeft
          text: root.message ? FoamyI18n.t(root.message) : !root.connected ? FoamyI18n.t("Connect your AirPods in Bluetooth to use the controls.") : ""
          textFormat: Text.PlainText
          font.family: FoamyStyle.fontFamily
          font.pixelSize: FoamyStyle.font.subtitle
          wrapMode: Text.Wrap
          color: root.failed || (root.device && root.message) ? FoamyPalette.onSurface(FoamyPalette.error) : FoamyPalette.secondaryText
        }
        FoamyButton {
          id: retryButton
          visible: root.failed
          text: FoamyI18n.t("Retry")
          iconName: "refresh-cw"
          hasCursor: root.cursorKey === "retry"
          cursorByKeys: cursor.byKeys
          onClicked: root.retryRequested()
          onHoveredChanged: if (hovered)
            root.hover("retry")
        }

        ChoiceGroup {
          id: listening
          width: parent.width
          enabled: !root.busy
          title: FoamyI18n.t("Listening mode")
          withIcons: true
          setting: "noise"
          choices: root.device ? root.device.modes : []
          selection: root.device ? root.device.mode : ""
          cursorKey: root.cursorKey
          byKeys: cursor.byKeys
          onPointed: key => root.hover(key)
          onChosen: (key, value) => root.writeRequested(key, value)
        }
        AdaptiveLevel {
          id: slider
          width: parent.width
          visible: root.adaptive
          enabled: !root.busy
          level: root.device ? root.device.level : 0
          hasCursor: root.cursorKey === "level"
          byKeys: cursor.byKeys
          onPointed: at => {
            if (!cursor.byKeys || at.x !== pointer.atKey.x || at.y !== pointer.atKey.y)
              root.hover("level")
          }
          onChanged: (key, value) => root.writeRequested(key, value)
        }
        Column {
          width: parent.width
          visible: root.offersConversation || root.offersOneBud
          enabled: !root.busy
          FoamyToggle {
            id: conversation
            width: parent.width
            visible: root.offersConversation
            label: FoamyI18n.t("Conversation Awareness")
            checked: root.offersConversation && root.device.conversation
            hasCursor: root.cursorKey === "conversation"
            cursorByKeys: cursor.byKeys
            onHovered: over => {
              if (over)
                root.hover("conversation")
            }
            onClicked: root.writeRequested("conversational_awareness", String(!checked))
          }
          FoamyToggle {
            id: single
            width: parent.width
            visible: root.offersOneBud
            label: FoamyI18n.t("Noise cancellation with one AirPod")
            checked: root.offersOneBud && root.device.oneBud
            hasCursor: root.cursorKey === "single"
            cursorByKeys: cursor.byKeys
            onHovered: over => {
              if (over)
                root.hover("single")
            }
            onClicked: root.writeRequested("one_bud_anc", String(!checked))
          }
        }

        ChoiceGroup {
          id: pause
          width: parent.width
          enabled: !root.busy
          title: FoamyI18n.t("Pause playback")
          setting: "ear_detection"
          choices: root.device ? root.device.ears : []
          selection: root.device ? root.device.ear : ""
          cursorKey: root.cursorKey
          byKeys: cursor.byKeys
          onPointed: key => root.hover(key)
          onChosen: (key, value) => root.writeRequested(key, value)
        }
        ChoiceGroup {
          id: microphone
          width: parent.width
          enabled: !root.busy
          title: root.connected ? FoamyI18n.t(root.device.microphoneTitle) : ""
          setting: "microphone"
          choices: root.device ? root.device.microphones : []
          selection: root.device ? root.device.microphone : ""
          cursorKey: root.cursorKey
          byKeys: cursor.byKeys
          onPointed: key => root.hover(key)
          onChosen: (key, value) => root.writeRequested(key, value)
        }
      }
    }
  }

  FoamySettingsPage {
    id: settingsPage
    anchors.fill: parent
    visible: root.editing
    saving: root.queue ? root.queue.busy : false
    error: root.queue && root.queue.error ? FoamyI18n.t(root.queue.error) : ""
    retryable: root.queue ? root.queue.canRetry : false
    onBack: root.back()
    onRetry: root.queue?.retry()
    onVisibleChanged: if (visible) {
      resetScroll()
      focusBack()
    }

    FoamySettingsSection {
      width: parent.width
      title: FoamyI18n.t("Bar")
      FoamyToggle {
        width: parent.width
        label: FoamyI18n.t("Hide when disconnected")
        checked: root.queue ? root.queue.value("hideWhenDisconnected") : true
        onClicked: root.queue?.save("hideWhenDisconnected", !checked)
      }
      FoamyToggle {
        width: parent.width
        label: FoamyI18n.t("Show battery in the bar")
        description: FoamyI18n.t("The lower earbud level always appears at 20% or less while discharging.")
        checked: root.queue ? root.queue.value("showBattery") : false
        onClicked: root.queue?.save("showBattery", !checked)
      }
    }
  }
}
