import QtQuick
import LittleArms

// Keep the mouse grab on the original row. Only Rex changes the model,
// once on release, so dragging an inactive item doesn't also select it.
MouseArea {
    id: area
    required property Flickable viewport
    required property string hostKey
    required property string sessionId
    property string windowId: ""
    property bool horizontal: false
    property bool canMove: true
    // Content coordinate -> { at, before } or { transfer } for another session.
    required property var locate
    property point start
    property point pointer
    property bool moved: false
    readonly property bool dragging: moved && pressed
    property var destination: null
    anchors.fill: parent
    preventStealing: canMove
    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor

    function inside() {
        return pointer.x >= 0 && pointer.x < viewport.width && pointer.y >= 0 && pointer.y < viewport.height;
    }
    // A drop at the center of a neighbour should cross it in either
    // direction, including when the layout starts on a fractional pixel.
    function insertionSlot(position, size, source) {
        const bias = position < source * size ? -1 : 1;
        return Math.round((position + bias) / size);
    }
    function updateTarget() {
        destination = inside() && canMove
            ? locate(horizontal ? pointer.x + viewport.contentX : pointer.y + viewport.contentY) : null;
    }
    onPressed: mouse => {
        moved = false;
        start = mapToItem(viewport, mouse.x, mouse.y);
    }
    onPositionChanged: mouse => {
        if (!(mouse.buttons & Qt.LeftButton) || !canMove) return;
        pointer = mapToItem(viewport, mouse.x, mouse.y);
        if (Math.hypot(pointer.x - start.x, pointer.y - start.y) > 6) moved = true;
        if (dragging) updateTarget();
    }
    onCanceled: destination = null
    onReleased: mouse => {
        if (!moved || mouse.button !== Qt.LeftButton) return;
        pointer = mapToItem(viewport, mouse.x, mouse.y);
        updateTarget();
        const target = destination;
        destination = null;
        if (!target) return;
        if (target.transfer) {
            Nav.run("client.tab.move_to_session", {
                session_id: sessionId, window_id: windowId, to_session_id: target.transfer
            });
        } else if (windowId) {
            Workspace.callHost(hostKey, "session.move_window", JSON.stringify({
                session_id: sessionId, window_id: windowId, before_window_id: target.before
            }));
        } else {
            Workspace.callHost(hostKey, "session.move", JSON.stringify({
                session_id: sessionId, before_session_id: target.before
            }));
        }
    }

    // Scroll at the viewport edges even when the pointer stops moving.
    Timer {
        running: area.dragging
        interval: 24
        repeat: true
        onTriggered: {
            if (!area.inside()) return;
            const v = area.viewport;
            const pos = area.horizontal ? area.pointer.x : area.pointer.y;
            const size = area.horizontal ? v.width : v.height;
            const max = (area.horizontal ? v.contentWidth : v.contentHeight) - size;
            const delta = pos < 20 ? -8 : pos > size - 20 ? 8 : 0;
            if (delta && max > 0) {
                if (area.horizontal) v.contentX = Math.max(0, Math.min(max, v.contentX + delta));
                else v.contentY = Math.max(0, Math.min(max, v.contentY + delta));
                area.updateTarget();
            }
        }
    }
    Rectangle {
        parent: area.viewport.contentItem
        visible: area.destination !== null && !area.destination.transfer
        readonly property real edge: visible ? area.destination.at : 0
        z: 10
        color: Style.t.accent
        radius: 1
        x: area.horizontal ? Math.max(0, Math.min(area.viewport.contentWidth - 2, edge - 1)) : 9
        y: area.horizontal ? 4 : Math.max(0, edge - 1)
        width: area.horizontal ? 2 : area.viewport.width - 20
        height: area.horizontal ? area.viewport.height - 8 : 2
    }
}
