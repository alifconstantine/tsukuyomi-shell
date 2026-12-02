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
    readonly property var hubStatus: statusData.hubStatus || ({})
    readonly property var envInfo: statusData.environment || ({})
    readonly property bool loggedIn: !!hubStatus.loggedIn
    readonly property var accountInfo: hubStatus.account || ({})
    readonly property var creditsInfo: hubStatus.credits || null
    readonly property var quotasList: Array.isArray(hubStatus.quotas) ? hubStatus.quotas : []
    readonly property var availableModels: Array.isArray(hubStatus.availableModels) ? hubStatus.availableModels : []
    readonly property string activeModel: String(hubStatus.activeModel || "")
    readonly property string activeProvider: String(hubStatus.activeProvider || "const")
    readonly property bool computerUseEnabled: !!hubStatus.enableComputerUse
    readonly property bool browserUseEnabled: !!hubStatus.enableBrowserUse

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
        page.statusNotice = I18n.tr("Checking GitHub Releases for Const Harness...");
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

    function formatUsd(amount) {
        const num = Number(amount);
        if (!isFinite(num))
            return "$0.00";
        return "$" + num.toFixed(num < 1 ? 4 : 2);
    }

    function formatSyncAge(tsMs) {
        const n = Number(tsMs);
        if (!isFinite(n) || n <= 0)
            return "";
        const sec = Math.max(0, Math.floor((Date.now() - n) / 1000));
        if (sec < 60)
            return I18n.tr("just now");
        const mins = Math.floor(sec / 60);
        if (mins < 60)
            return mins + "m ago";
        const hrs = Math.floor(mins / 60);
        if (hrs < 24)
            return hrs + "h ago";
        return Math.floor(hrs / 24) + "d ago";
    }

    Process {
        id: statusProc
        command: ["tsukuyomi-harness", "status"]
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
        command: ["tsukuyomi-harness", "check-update"]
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
                        ? I18n.tr("Const Harness is up to date (v") + parsed.release.version + ")."
                        : I18n.tr("Latest Arch release ready: v") + parsed.release.version;
                }
            } else {
                const detail = (parsed && parsed.error) || updateCheckErr.text.trim();
                page.statusNotice = detail || I18n.tr("Could not reach Const Harness releases.");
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
                page.statusNotice = detail || I18n.tr("The Const Harness action could not finish.");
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
        title: I18n.tr("Const Harness")
        eyebrow: I18n.tr("EXTENSIONS")
        blurb: I18n.tr("Install and manage the native Const Harness AI desktop workspace, Super+Alt+Space summon shortcut, account quota, and default model.")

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
                            ? I18n.tr("Installed as an Arch pacman package and available in App Launcher.")
                            : I18n.tr("Downloads the verified Linux x64 .pacman package from Const Harness Releases and registers it in App Launcher.")
                    }

                    Flow {
                        width: parent.width
                        spacing: Tokens.s2

                        Btn {
                            visible: !page.installed
                            text: page.busy ? I18n.tr("Working...") : I18n.tr("Install Const Harness")
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-harness", "install"],
                                I18n.tr("Const Harness installed and added to App Launcher.")
                            )
                        }

                        Btn {
                            visible: page.installed
                            text: I18n.tr("Open Const Harness")
                            enabled: !page.busy
                            onAct: Quickshell.execDetached(["tsukuyomi-harness", "launch"])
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
                                ["tsukuyomi-harness", "update"],
                                I18n.tr("Const Harness updated.")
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
                                ["tsukuyomi-harness", "uninstall"],
                                I18n.tr("Const Harness removed.")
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

            // ─── Shortcut & Desktop Integration ────────────────────────────
            SettingCard {
                width: parent.width
                visible: page.installed
                title: I18n.tr("Shortcut & Automation")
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
                        text: I18n.tr("When enabled, press Super + Alt + Space anywhere to focus or launch Const Harness.")
                    }

                    Flow {
                        width: parent.width
                        spacing: Tokens.s2

                        Btn {
                            text: I18n.tr("Super + Alt + Space: ") + (page.shortcutEnabled ? I18n.tr("ON") : I18n.tr("OFF"))
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-harness", page.shortcutEnabled ? "disable" : "enable"],
                                page.shortcutEnabled
                                    ? I18n.tr("Const Harness shortcut disabled.")
                                    : I18n.tr("Const Harness shortcut enabled (Super + Alt + Space).")
                            )
                        }

                        Btn {
                            text: I18n.tr("Computer Use: ") + (page.computerUseEnabled ? I18n.tr("ON") : I18n.tr("OFF"))
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-harness", "set-automation", "computer", page.computerUseEnabled ? "false" : "true"],
                                I18n.tr("Updated Computer Use setting.")
                            )
                        }

                        Btn {
                            text: I18n.tr("Browser Use: ") + (page.browserUseEnabled ? I18n.tr("ON") : I18n.tr("OFF"))
                            enabled: !page.busy
                            onAct: page.runAction(
                                ["tsukuyomi-harness", "set-automation", "browser", page.browserUseEnabled ? "false" : "true"],
                                I18n.tr("Updated Browser Use setting.")
                            )
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        color: Tsukuyomi.Style.muted
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fSmall
                        text: I18n.tr("Keyring: ") + (page.envInfo.keyringActive ? I18n.tr("Active") : I18n.tr("Inactive"))
                            + "  ·  " + I18n.tr("AT-SPI2: ") + (page.envInfo.atspiInstalled ? I18n.tr("Ready") : I18n.tr("Missing"))
                            + "  ·  " + I18n.tr("Clipboard: ") + (page.envInfo.wlClipboardInstalled ? I18n.tr("Wayland Ready") : I18n.tr("Missing"))
                    }
                }
            }

            // ─── Account & Quota ───────────────────────────────────────────
            SettingCard {
                width: parent.width
                visible: page.installed
                title: I18n.tr("Account & Quota")
                collapsible: false

                Column {
                    x: Tokens.s4
                    width: parent.width - 2 * x
                    topPadding: Tokens.s3
                    bottomPadding: Tokens.s4
                    spacing: Tokens.s3

                    Text {
                        width: parent.width
                        visible: !page.loggedIn
                        wrapMode: Text.WordWrap
                        color: Tsukuyomi.Style.secondary
                        font.family: Tokens.ui
                        font.pixelSize: Tokens.fSmall
                        text: I18n.tr("Not signed in yet. Open Const Harness to sign in — your account balance and provider quotas will appear here automatically.")
                    }

                    Column {
                        width: parent.width
                        visible: page.loggedIn
                        spacing: Tokens.s3

                        Row {
                            width: parent.width
                            spacing: Tokens.s4

                            Column {
                                spacing: 2
                                Text {
                                    text: String(page.accountInfo.name || page.accountInfo.email || I18n.tr("Signed in"))
                                    color: Tsukuyomi.Style.text
                                    font.family: Tokens.ui
                                    font.pixelSize: Tokens.fBody
                                    font.weight: Font.Medium
                                }
                                Text {
                                    visible: !!page.accountInfo.email && page.accountInfo.name !== page.accountInfo.email
                                    text: String(page.accountInfo.email || "")
                                    color: Tsukuyomi.Style.secondary
                                    font.family: Tokens.ui
                                    font.pixelSize: Tokens.fSmall
                                }
                            }

                            Column {
                                visible: page.creditsInfo !== null && page.creditsInfo.availableUsd !== undefined
                                spacing: 2
                                Text {
                                    text: I18n.tr("Const Credits")
                                    color: Tsukuyomi.Style.muted
                                    font.family: Tokens.ui
                                    font.pixelSize: Tokens.fSmall
                                }
                                Text {
                                    text: page.creditsInfo ? page.formatUsd(page.creditsInfo.availableUsd) : ""
                                    color: Tsukuyomi.Style.text
                                    font.family: Tokens.mono
                                    font.pixelSize: Tokens.fBody
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        Text {
                            visible: page.hubStatus.updatedAt !== undefined
                            text: I18n.tr("Last synced: ") + page.formatSyncAge(page.hubStatus.updatedAt)
                            color: Tsukuyomi.Style.muted
                            font.family: Tokens.ui
                            font.pixelSize: Tokens.fSmall
                        }

                        Repeater {
                            model: page.quotasList

                            delegate: Rectangle {
                                id: quotaCard
                                required property var modelData
                                width: parent ? parent.width : 0
                                implicitHeight: quotaCol.implicitHeight + Tokens.s4
                                radius: 8
                                color: Tsukuyomi.Style.surface
                                border.width: 1
                                border.color: Tsukuyomi.Style.line

                                Column {
                                    id: quotaCol
                                    x: Tokens.s3
                                    y: Tokens.s2
                                    width: parent.width - 2 * x
                                    spacing: Tokens.s2

                                    Text {
                                        width: parent.width
                                        text: String(quotaCard.modelData.provider || "")
                                            + (quotaCard.modelData.planType ? "  ·  " + String(quotaCard.modelData.planType) : "")
                                        color: Tsukuyomi.Style.text
                                        font.family: Tokens.ui
                                        font.pixelSize: Tokens.fSmall
                                        font.weight: Font.Medium
                                    }

                                    Repeater {
                                        model: Array.isArray(quotaCard.modelData.windows) ? quotaCard.modelData.windows : []

                                        delegate: Column {
                                            id: winRow
                                            required property var modelData
                                            readonly property real remPct: winRow.modelData.remainingPercent !== undefined
                                                ? Math.max(0, Math.min(100, Number(winRow.modelData.remainingPercent)))
                                                : (winRow.modelData.usedPercent !== undefined
                                                    ? Math.max(0, Math.min(100, 100 - Number(winRow.modelData.usedPercent)))
                                                    : 100)
                                            width: parent ? parent.width : 0
                                            spacing: 4

                                            Item {
                                                width: parent.width
                                                height: winLabel.implicitHeight

                                                Text {
                                                    id: winLabel
                                                    anchors.left: parent.left
                                                    text: String(winRow.modelData.label || "")
                                                    color: Tsukuyomi.Style.secondary
                                                    font.family: Tokens.ui
                                                    font.pixelSize: Tokens.fSmall
                                                }
                                                Text {
                                                    anchors.right: parent.right
                                                    text: String(winRow.modelData.detail || (Math.round(winRow.remPct) + "% left"))
                                                    color: Tsukuyomi.Style.muted
                                                    font.family: Tokens.mono
                                                    font.pixelSize: Tokens.fSmall
                                                }
                                            }

                                            Rectangle {
                                                width: parent.width
                                                height: 6
                                                radius: 3
                                                color: Tsukuyomi.Style.line

                                                Rectangle {
                                                    width: parent.width * (winRow.remPct / 100.0)
                                                    height: parent.height
                                                    radius: 3
                                                    color: Tsukuyomi.Style.accent
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ─── Default Model Selection ───────────────────────────────────
            SettingCard {
                width: parent.width
                visible: page.installed && page.availableModels.length > 0
                title: I18n.tr("Default Model")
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
                        text: I18n.tr("Active: ") + (page.activeModel !== "" ? page.activeModel : I18n.tr("Default"))
                            + "  ·  " + I18n.tr("Provider: ") + page.activeProvider
                    }

                    Flow {
                        width: parent.width
                        spacing: Tokens.s2

                        Repeater {
                            model: page.availableModels

                            delegate: Btn {
                                id: modelBtn
                                required property var modelData
                                readonly property bool isActive: String(modelBtn.modelData.id) === page.activeModel
                                text: (isActive ? "✓ " : "") + String(modelBtn.modelData.name || modelBtn.modelData.id)
                                enabled: !page.busy && !isActive
                                onAct: page.runAction(
                                    [
                                        "tsukuyomi-harness",
                                        "set-model",
                                        String(modelBtn.modelData.providerId || "const"),
                                        String(modelBtn.modelData.id)
                                    ],
                                    I18n.tr("Default model switched to ") + String(modelBtn.modelData.name || modelBtn.modelData.id) + "."
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
