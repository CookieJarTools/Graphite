pragma Singleton
// How the taskbar's clock reads (Personalisation): 24-hour or 12-hour, with or without
// seconds, and the date under it or not. Kept in settings.json as clock { twelveHour,
// seconds, hideDate }.
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var values: ShellSettings.values && ShellSettings.values.clock ? ShellSettings.values.clock : ({})
    readonly property bool twelveHour: values.twelveHour === true
    readonly property bool seconds: values.seconds === true
    readonly property bool showDate: values.hideDate !== true

    readonly property string timeFormat: (twelveHour ? "h:mm" : "HH:mm") + (seconds ? ":ss" : "") + (twelveHour ? " AP" : "")
    readonly property string hourFormat: twelveHour ? "h" : "HH"

    function format(date, pattern) {
        return Qt.formatDateTime(date, pattern);
    }

    function set(key, value) {
        ShellSettings.update(settings => {
            settings.clock = Object.assign({}, settings.clock || {}, { [key]: value });
        });
    }
}
