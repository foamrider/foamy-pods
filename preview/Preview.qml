pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import "../kit"
import ".." as Pods
import "../Model.js" as Model
import "Fixture.js" as Fixture

Item {
  id: preview

  required property QtObject bar
  required property Item anchorItem
  property var previewStates: ["pro", "max", "basic", "nearby", "disconnected", "loading", "error", "settings", "narrow"]
  property string previewState: "pro"
  readonly property var popup: card

  FoamyPopup {
    id: card
    anchorItem: preview.anchorItem
    bar: preview.bar
    open: true
    contentWidth: fittedContentWidth(preview.previewState === "narrow" ? Style.space(278) : FoamyStyle.popupWidth)
    body: Component {
      Pods.PodsView {
        failed: preview.previewState === "error"
        editing: preview.previewState === "settings"
        message: failed ? "Cannot reach Pods. Check that podsd.service is running." : preview.previewState === "loading" ? "Connecting to Pods…" : ""
        device: message ? null : Model.parse(Fixture.sample(preview.previewState))
      }
    }
  }
}
