import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool active: false
    property bool streaming: false
    property bool ledfxRunning: false
    property bool prismRunning: false
    property string input: "music"
    property bool ready: false
    property string lastError: ""
    readonly property bool busy: proc.running
    property var args: ["status"]

    function run(args): void {
        if (proc.running)
            return;
        root.args = args;
        proc.running = true;
    }

    function refresh(): void {
        root.run(["status"]);
    }

    onActiveChanged: if (root.active)
        root.refresh()

    Timer {
        interval: 3000
        repeat: true
        running: root.active
        onTriggered: root.refresh()
    }

    Process {
        id: proc
        command: [Quickshell.env("HOME") + "/.local/bin/matrix-sync"].concat(root.args)
        stdout: StdioCollector {
            id: output
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.lastError = "matrix " + root.args[0] + " failed";
                return;
            }

            const lines = output.text.trim().split("\n");
            if (lines[0]) {
                try {
                    const status = JSON.parse(lines[lines.length - 1]);
                    root.streaming = !!status.streamer;
                    root.ledfxRunning = !!status.ledfx;
                    root.prismRunning = !!status.prism;
                    root.input = status.input === "mic" ? "mic" : "music";
                    root.ready = true;
                } catch (e) {
                    root.lastError = "matrix status unavailable";
                    return;
                }
            } else if (root.args[0] === "status") {
                root.lastError = "matrix status unavailable";
                return;
            }
            root.lastError = "";
        }
    }
}
