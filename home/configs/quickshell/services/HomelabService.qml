import QtQuick
import Quickshell
import Quickshell.Io

// Homelab status for the home module. `reachable` tracks whether the cluster API
// answers from here (on site or over NetBird); details load only on refresh().
Scope {
    id: root

    property bool reachable: false
    property var status: ({})
    readonly property bool pending: details.running
    property int misses: 0

    function check(): void {
        if (!probe.running)
            probe.running = true;
    }

    function refresh(): void {
        root.check();
        if (!details.running)
            details.running = true;
    }

    // Retry a first miss quickly so one dropped request does not hide the module.
    Timer {
        interval: root.reachable && root.misses > 0 ? 5000 : root.reachable ? 60000 : 20000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }

    Process {
        id: probe
        command: ["timeout", "8", "kubectl", "--request-timeout=4s", "get", "--raw", "/readyz"]
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: exitCode => {
            root.misses = exitCode === 0 ? 0 : root.misses + 1;
            if (exitCode === 0) {
                root.reachable = true;
            } else if (root.misses >= 2) {
                root.reachable = false;
                root.status = {};
            }
        }
    }

    Process {
        id: details
        command: ["laptop-health", "panel"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.status = JSON.parse(text);
                } catch (e) {
                    root.status = {};
                }
            }
        }
    }
}
