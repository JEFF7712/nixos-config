pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "Logic.js" as Logic

Scope {
    id: lock
    property string typed: ""
    property string verdict: ""
    property bool checkingFace: false
    property bool passwordRejected: false

    function attempt(face: bool): void {
        if (!session.secure || pam.active || (!face && typed.length === 0))
            return;
        clearFeedback();
        checkingFace = face;
        if (!pam.start())
            verdict = "Authentication is unavailable.";
    }

    function clearFeedback(): void {
        verdict = "";
        passwordRejected = false;
    }
    PamContext {
        id: pam
        config: (Quickshell.env("FOLIO_PAM_CONFIG") || "hyprlock") + (lock.checkingFace ? "-face" : "")
        configDirectory: Quickshell.env("FOLIO_PAM_DIRECTORY") || "/etc/pam.d"
        onPamMessage: {
            if (!responseRequired)
                return;
            if (lock.checkingFace) {
                abort();
                lock.verdict = "Face ID could not unlock.";
            } else {
                respond(lock.typed);
            }
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                lock.typed = "";
                lock.clearFeedback();
                ShellState.locked = false;
            } else if (result === PamResult.Error) {
                if (!lock.checkingFace)
                    lock.typed = "";
                lock.verdict = "Authentication is unavailable.";
            } else if (lock.checkingFace) {
                lock.verdict = "Face ID could not unlock.";
            } else {
                lock.typed = "";
                lock.passwordRejected = true;
                lock.verdict = result === PamResult.MaxTries ? "Too many tries. Wait a moment." : "Password didn’t match. Try again.";
            }
        }
    }
    // lock-screen waits on this: "locked" only once niri confirms the lock.
    IpcHandler {
        target: "lock"
        function state(): string {
            return session.secure ? "locked" : (ShellState.locked ? "pending" : "unlocked");
        }
    }
    WlSessionLock {
        id: session
        locked: ShellState.locked
        WlSessionLockSurface {
            id: surface
            readonly property real u: Theme.unit(screen)
            color: Theme.bg
            SystemClock {
                id: clock
                precision: SystemClock.Seconds
            }
            Image {
                anchors.bottom: parent.bottom
                width: parent.width
                height: Math.round(width * 360 / 640)
                source: "file://" + Theme.pagePath
                smooth: false
                cache: false
            }
            Small {
                anchors {
                    right: parent.right
                    rightMargin: 36 * surface.u
                }
                y: 19 * surface.u
                screen: surface.screen
                lit: false
                text: "locked"
            }
            Small {
                x: 36 * surface.u
                anchors {
                    bottom: parent.bottom
                    bottomMargin: 19 * surface.u
                }
                screen: surface.screen
                text: Qt.formatDateTime(clock.date, "h:mm:ss AP")
                Rectangle {
                    z: -1
                    anchors.fill: parent
                    anchors.margins: -8 * surface.u
                    color: Theme.bg
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: field.forceActiveFocus()
            }
            Column {
                id: words
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * (0.15 + (1 - opacity) * 0.012)
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                }
                width: Math.min(1140 * surface.u, parent.width * 0.7)
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: "It is " + Logic.spokenTime(clock.date) + " on a " + Qt.formatDateTime(clock.date, "dddd") + ". This desk is locked."
                    color: Theme.fg
                    lineHeight: 1.12
                    font {
                        family: Theme.serif
                        pixelSize: 52 * surface.u
                    }
                }
                Item {
                    width: 1
                    height: 60 * surface.u
                }
                Row {
                    id: marks
                    anchors.horizontalCenter: parent.horizontalCenter
                    transform: Translate {
                        id: shake
                    }
                    SequentialAnimation {
                        id: refuse
                        NumberAnimation {
                            target: shake
                            property: "x"
                            to: -14 * surface.u
                            duration: 50
                        }
                        NumberAnimation {
                            target: shake
                            property: "x"
                            to: 14 * surface.u
                            duration: 80
                        }
                        NumberAnimation {
                            target: shake
                            property: "x"
                            to: -8 * surface.u
                            duration: 70
                        }
                        NumberAnimation {
                            target: shake
                            property: "x"
                            to: 0
                            duration: 70
                        }
                    }
                    Connections {
                        target: lock
                        function onPasswordRejectedChanged() {
                            if (lock.passwordRejected)
                                refuse.restart();
                        }
                    }
                    height: 20 * surface.u
                    spacing: 12 * surface.u
                    Repeater {
                        model: Math.min(lock.typed.length, 40)
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12 * surface.u
                            height: width
                            radius: width / 2
                            color: pam.active ? Theme.dim : Theme.fg
                        }
                    }
                }
                Item {
                    width: 1
                    height: 26 * surface.u
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    height: Math.max(implicitHeight, font.pixelSize * 1.15)
                    text: pam.active ? "" : lock.verdict
                    color: lock.passwordRejected ? Theme.signal : Theme.dim
                    font {
                        family: Theme.serif
                        pixelSize: 30 * surface.u
                        italic: true
                    }
                }
                Item {
                    width: 1
                    height: 20 * surface.u
                }
                Rectangle {
                    id: faceButton
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: faceLabel.implicitWidth + 24 * surface.u
                    height: Math.max(36, 44 * surface.u)
                    radius: height / 2
                    enabled: session.secure && !pam.active
                    color: faceClick.containsMouse ? Theme.faint : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Retry Face ID"
                    Accessible.onPressAction: lock.attempt(true)

                    Text {
                        id: faceLabel
                        anchors.centerIn: parent
                        text: "Retry Face ID · F5"
                        font.family: Theme.mono
                        font.pixelSize: Theme.small(surface.screen)
                        font.capitalization: Font.AllUppercase
                        color: faceButton.enabled ? Theme.fg : Theme.dim
                    }
                    MouseArea {
                        id: faceClick
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lock.attempt(true)
                    }
                }
            }
            TextInput {
                id: field
                width: 1
                height: 1
                opacity: 0
                focus: true
                echoMode: TextInput.NoEcho
                enabled: !pam.active
                text: lock.typed
                onTextEdited: {
                    lock.typed = text;
                    lock.clearFeedback();
                }
                onAccepted: lock.attempt(false)
                Keys.onEscapePressed: {
                    lock.typed = "";
                    lock.clearFeedback();
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_F5) {
                        if (!event.isAutoRepeat)
                            lock.attempt(true);
                        event.accepted = true;
                    }
                }
                onEnabledChanged: {
                    if (enabled)
                        forceActiveFocus();
                }
                Component.onCompleted: forceActiveFocus()
            }
        }
    }
}
