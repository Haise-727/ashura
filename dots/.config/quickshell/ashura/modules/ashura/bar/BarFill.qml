import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick

// The fill of anything on the bar that has a body: the bar itself, a pill, the
// island. Solid by default; with frosted glass on (BarGlass) it lets the
// blurred wallpaper through, except while it `solid`ly must: the dashboard is
// hanging from it, or a window sits under the bar. All three styles share it,
// so they change together.
Rectangle {
    id: root
    // True when the fill must not be see-through right now.
    property bool solid: false
    readonly property real strength: (BarGlass.enabled && !solid) ? BarGlass.tint : 1
    color: ColorUtils.transparentize(Appearance.colors.colBarSurface, 1 - strength)
    Behavior on color { ColorAnimation { duration: 200 } }
}
