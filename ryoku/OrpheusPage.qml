pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Ryoku.Ui
import Ryoku.Ui.Singletons
import ".."
import "../tsukuyomi" as Tsukuyomi

Item {
    id: page

    property var hub
    readonly property bool fullBleed: true

    property var statusData: ({})
    readonly property bool installed: !!statusData.installed
    readonly property string installedVersion: String(statusData.version || "")
    readonly property bool shortcutEnabled: statusData.enabled !== false
    readonly property bool appRunning: !!statusData.running
    readonly property var latestRelease: statusData.latestRelease || null
    readonly property bool updateAvailable: !!statusData.updateAvailable
    readonly property var envInfo: statusData.environment || ({})

    property bool confirmUninstall: false
    property string statusNotice: ""
    property bool busy: statusProc.running || updateCheckProc.running || actionProc.running

    function refreshStatus() {
        if (!statusProc.running)
            statusProc.running = true;
    }

    function checkUpdates() {
        if (busy)
            return;
        page.statusNotice = I18n.tr("Checking GitHub Releases for Orpheus...");
        updateCheckProc.running = true;
    }

    function runAction(cmd, notice) {
        if (actionProc.running)
            return;
        page.confirmUninstall = false;
        page.statusNotice = "";
        actionProc.successNotice = notice || "";
        actionProc.command = cmd;
        actionProc.running = true;
    }

    Process {
        id: statusProc
        command: ["tsukuyomi-orpheus", "status"]
        running: true
        stdout: StdioCollector { id: statusOut }
        onExited: code => {
            if (code === 0) {
                try {
                    page.statusData = JSON.parse(statusOut.text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: updateCheckProc
        command: ["tsukuyomi-orpheus", "check-update"]
        stdout: StdioCollector { id: updateCheckOut }
        stderr: StdioCollector { id: updateCheckErr }
        onExited: code => {
            let parsed = null;
            try {
                parsed = JSON.parse(updateCheckOut.text);
            } catch (e) {}
            if (code === 0 && parsed && parsed.ok) {
                if (parsed.updateAvailable && parsed.release) {
                    page.statusNotice = I18n.tr("Update available: v") + parsed.release.version;
                } else if (parsed.release) {
                    page.statusNotice = page.installed
                        ? I18n.tr("Orpheus is up to date (v") + parsed.release.version + ")."
                        : I18n.tr("Latest Arch release ready: v") + parsed.release.version;
                }
            } else {
                const detail = (parsed && parsed.error) || updateCheckErr.text.trim();
                page.statusNotice = detail || I18n.tr("Could not reach Orpheus releases.");
            }
            page.refreshStatus();
        }
    }

    Process {
        id: actionProc
        property string successNotice: ""
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: code => {
            if (code !== 0) {
                let detail = actionErr.text.trim();
                try {
                    const parsed = JSON.parse(actionOut.text);
                    if (parsed && parsed.error)
                        detail = parsed.error;
                } catch (e) {}
                page.statusNotice = detail || I18n.tr("The Orpheus action could not finish.");
            } else {
                page.statusNotice = actionProc.successNotice;
            }
            page.refreshStatus();
        }
    }

    SchemaPage {
        id: settings

        anchors.fill: parent
        anchors.margins: Tokens.s6
        schema: []
        draft: null
        defaults: ({})
        title: I18n.tr("Orpheus")
        eyebrow: I18n.tr("EXTENSIONS")
        blurb: I18n.tr("Install and manage the native Orpheus desktop music player, Super+J summon shortcut, and Dynamic Notch MPRIS integration.")

        Column {
            width: parent.width
            spacing: Tokens.s4

            Text {
                width: parent.width
                visible: page.statusNotice !== ""
                text: page.statusNotice
                color: Tsukuyomi.Style.secondary
                font.family: Tokens.ui
                font.pixelSize: Tokens.fSmall
                wrapMode: Text.WordWrap
            }

            // ─── Installation & Updates ────────────────────────────────────
            SettingCard {
                width: parent.width
                title: I18n.tr("Application & Releases")
                collapsible: false

                Column {
                    x: Tokens.s4
                    width: parent.width - 2 * x
                    topPadding: Tokens.s3
                    bottomPadding: Tokens.s4
                    spacing: Tokens.s3

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: Tsukuyomi.Style.text
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fBody
                        font.weight: Font.Medium
                        text: {
                            if (!page.installed) {
                                return I18n.tr("Not installed")
                                    + (page.latestRelease && page.latestRelease.version
                                        ? "  ·  " + I18n.tr("Latest release: v") + page.latestRelease.version
                                        : "");
                            }
                            let line = I18n.tr("Installed");
                            if (page.installedVersion !== "")
                                line += " (v" + page.installedVersion + ")";
                            line += "  ·  " + (page.appRunning ? I18n.tr("Running") : I18n.tr("Ready"));
                            if (page.updateAvailable && page.latestRelease && page.latestRelease.version)
                                line += "  ·  " + I18n.tr("Update available: v") + page.latestRelease.version;
                            return line;
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: Tsukuyomi.Style.secondary
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fSmall
                        text: page.installed
                            ? I18n.tr("Installed natively as an Arch pacman package with bundled libmpv and MPRIS media controls.")
                            : I18n.tr("Downloads the verified Linux x64 .pacman package from Orpheus Releases and registers it in App Launcher.")
                    }

                    Flow {
                        width: parent.width
                        spacing: Tokens.s2

                        Btn {
                            visible: !page.installed
                            text: page.busy ? I18n.tr("Working...") : I18n.tr("Install Orpheus")
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-orpheus", "install"],
                                I18n.tr("Orpheus installed and added to App Launcher.")
                            )
                        }

                        Btn {
                            visible: page.installed
                            text: I18n.tr("Open Orpheus")
                            enabled: !page.busy
                            onAct: Quickshell.execDetached(["tsukuyomi-orpheus", "launch"])
                        }

                        Btn {
                            text: I18n.tr("Refresh / Check Updates")
                            enabled: !page.busy
                            onAct: page.checkUpdates()
                        }

                        Btn {
                            visible: page.installed && page.updateAvailable && page.latestRelease !== null
                            text: I18n.tr("Update to v") + (page.latestRelease ? page.latestRelease.version : "")
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-orpheus", "update"],
                                I18n.tr("Orpheus updated.")
                            )
                        }

                        Btn {
                            visible: page.installed && !page.confirmUninstall
                            text: I18n.tr("Uninstall")
                            enabled: !page.busy
                            onAct: page.confirmUninstall = true
                        }

                        Btn {
                            visible: page.installed && page.confirmUninstall
                            text: I18n.tr("Confirm Uninstall")
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-orpheus", "uninstall"],
                                I18n.tr("Orpheus removed.")
                            )
                        }

                        Btn {
                            visible: page.installed && page.confirmUninstall
                            text: I18n.tr("Cancel")
                            enabled: !page.busy
                            onAct: page.confirmUninstall = false
                        }
                    }
                }
            }

            // ─── Shortcut & Media Integration ──────────────────────────────
            SettingCard {
                width: parent.width
                visible: page.installed
                title: I18n.tr("Shortcut & Media Integration")
                collapsible: false

                Column {
                    x: Tokens.s4
                    width: parent.width - 2 * x
                    topPadding: Tokens.s3
                    bottomPadding: Tokens.s4
                    spacing: Tokens.s3

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: Tsukuyomi.Style.secondary
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fSmall
                        text: I18n.tr("When enabled, press Super + J anywhere to focus or launch Orpheus. Playback controls and album art sync automatically to Dynamic Notch and QS Bar via MPRIS.")
                    }

                    Flow {
                        width: parent.width
                        spacing: Tokens.s2

                        Btn {
                            text: I18n.tr("Super + J: ") + (page.shortcutEnabled ? I18n.tr("ON") : I18n.tr("OFF"))
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-orpheus", page.shortcutEnabled ? "disable" : "enable"],
                                page.shortcutEnabled
                                    ? I18n.tr("Orpheus shortcut disabled.")
                                    : I18n.tr("Orpheus shortcut enabled (Super + J).")
                            )
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: Tsukuyomi.Style.muted
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fSmall
                        text: I18n.tr("Audio Engine (libmpv): ") + (page.envInfo.mpvReady ? I18n.tr("Ready") : I18n.tr("Missing"))
                            + "  ·  " + I18n.tr("MPRIS: ") + (page.envInfo.mprisActive ? I18n.tr("Active") : (page.envInfo.playerctlInstalled ? I18n.tr("Standby") : I18n.tr("Unavailable")))
                    }
                }
            }
        }
    }
}
