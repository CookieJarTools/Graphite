// The Gallery's window (GalleryViewer.qml loads it), in the Music player's look: the folder's
// pictures and videos as thumbnails on the left (or Favourites, or the Library of places to
// look), and the one chosen on the right, large, with its name, size and date, and the controls.
// Pictures zoom with the wheel (around the pointer) or a double click and pan by dragging, turn
// a quarter at a time, and play as a slideshow; videos play with a bar to scrub along and their
// own volume. Full screen hides everything but the picture until the pointer moves.
// Keys: Left and Right go back and on, Shift with them seeks a video five seconds, Space plays,
// pauses or starts the slideshow, F full screen, R turns, + - 0 zoom, Ctrl+F searches the list,
// Escape steps out (the menu, full screen, the search, then the window).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.config
import qs.services

FloatingWindow {
    id: root

    visible: true
    title: "Gallery"
    implicitWidth: 1100
    implicitHeight: 740
    minimumSize: Qt.size(560, 480)
    color: Theme.paneBottom

    onVisibleChanged: if (!visible) Gallery.windowOpen = false

    property bool sidebarShown: true
    property bool searching: false
    property bool immersive: false
    property bool slideshow: false
    // The right-click menu: { items, x, y } in the window.
    property var menu: null
    // How the picture shown is turned (degrees) and zoomed (1 is fitted to the window); both go
    // back to none for the next one.
    property int turn: 0
    property real zoom: 1
    // Full screen's controls show while the pointer moves, and a few seconds after.
    property bool chromeAwake: true

    readonly property var current: Gallery.current
    readonly property bool isVideo: current !== null && current.kind === "video"
    readonly property var video: videoLoader.status === Loader.Ready ? videoLoader.item : null
    readonly property bool videoMissing: isVideo && videoLoader.status === Loader.Error
    readonly property bool sidebarVisible: sidebarShown && !immersive && width >= 720
    readonly property bool chromeShown: !immersive || chromeAwake || chromeHover.hovered || root.menu !== null
    readonly property string query: searchField.text.trim().toLowerCase()

    readonly property var shownPaths: {
        const paths = Gallery.pathsOf(Gallery.viewing);
        if (!query) return paths;
        return paths.filter(path => Gallery.fileName(path).toLowerCase().includes(query));
    }

    readonly property string listSummary: {
        if (Gallery.viewing === "library") return "Places to look";
        if (query) return shownPaths.length + (shownPaths.length === 1 ? " match" : " matches");
        return Gallery.countOf(Gallery.pathsOf(Gallery.viewing));
    }

    Connections {
        target: Gallery
        function onCurrentPathChanged() {
            root.turn = 0;
            root.zoom = 1;
            const index = root.shownPaths.indexOf(Gallery.currentPath);
            if (index >= 0 && Gallery.viewing === Gallery.source) thumbGrid.positionViewAtIndex(index, GridView.Contain);
        }
    }

    // ---------- words ----------

    // 3:07, or 1:02:09 past an hour.
    function clock(seconds) {
        const total = Math.max(0, Math.floor(seconds || 0));
        const two = value => String(value).padStart(2, "0");
        if (total >= 3600) return Math.floor(total / 3600) + ":" + two(Math.floor(total % 3600 / 60)) + ":" + two(total % 60);
        return Math.floor(total / 60) + ":" + two(total % 60);
    }

    function bytes(count) {
        if (!count) return "";
        const units = ["bytes", "KB", "MB", "GB"];
        let size = count;
        let unit = 0;
        while (size >= 1024 && unit < units.length - 1) {
            size /= 1024;
            unit++;
        }
        return (unit === 0 ? size : size.toFixed(size < 10 ? 1 : 0)) + " " + units[unit];
    }

    // "3 of 24 · 4032 × 3024 · 3.2 MB · 12 Dec 2026"
    readonly property string details: {
        if (!current) return "";
        const parts = [];
        const list = Gallery.sourcePaths;
        if (list.length > 1 && Gallery.currentIndex >= 0) parts.push((Gallery.currentIndex + 1) + " of " + list.length);
        const width = isVideo ? (video && video.frameWidth) || current.width : photoView.naturalWidth || current.width;
        const height = isVideo ? (video && video.frameHeight) || current.height : photoView.naturalHeight || current.height;
        if (width && height) parts.push(Math.round(width) + " × " + Math.round(height));
        if (isVideo && current.duration) parts.push(clock(current.duration));
        if (current.size) parts.push(bytes(current.size));
        if (current.modified) parts.push(new Date(current.modified * 1000).toLocaleDateString(Qt.locale(), "d MMM yyyy"));
        return parts.join("  ·  ");
    }

    // ---------- what the controls do ----------

    // Hands a drag to Hyprland, which moves the window as it would by a title bar.
    function startMove(item) {
        if (item.Window.window) item.Window.window.startSystemMove();
    }

    function goBy(step) {
        Gallery.step(step);
        keys.forceActiveFocus();
    }

    // The big button: a video plays or pauses; for pictures it starts and stops the slideshow.
    function togglePlayback() {
        if (isVideo) {
            if (video) video.togglePlayback();
            return;
        }
        if (current) slideshow = !slideshow;
    }

    // Hyprland makes the window full screen; the window itself hides all but the picture.
    function toggleFullscreen() {
        immersive = !immersive;
        pokeChrome();
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.fullscreen({ mode = \"fullscreen\", action = \"toggle\" })"]);
    }

    function pokeChrome() {
        chromeAwake = true;
        chromeSleep.restart();
    }

    function turnBy(degrees) {
        turn = (turn + degrees + 360) % 360;
        zoom = 1;
    }

    // Zooms to `wanted` (1 is fitted) keeping the point under (viewX, viewY) where it is.
    function zoomTo(wanted, viewX, viewY) {
        const clamped = Math.max(1, Math.min(photoView.maxZoom, wanted));
        const pointX = viewX === undefined ? photoView.width / 2 : viewX;
        const pointY = viewY === undefined ? photoView.height / 2 : viewY;
        const alongX = photoFrame.width > 0 ? (photoView.contentX + pointX - photoFrame.x) / photoFrame.width : 0.5;
        const alongY = photoFrame.height > 0 ? (photoView.contentY + pointY - photoFrame.y) / photoFrame.height : 0.5;
        zoom = clamped;
        photoView.contentX = Math.max(0, Math.min(photoView.contentWidth - photoView.width, photoFrame.x + alongX * photoFrame.width - pointX));
        photoView.contentY = Math.max(0, Math.min(photoView.contentHeight - photoView.height, photoFrame.y + alongY * photoFrame.height - pointY));
    }

    // A double click: fitted to actual pixels (or twice the size, for a picture smaller than the
    // window), and back.
    function toggleZoom(viewX, viewY) {
        if (zoom > 1.001) zoomTo(1, viewX, viewY);
        else zoomTo(photoView.fit < 0.999 ? 1 / photoView.fit : 2, viewX, viewY);
    }

    function itemMenu(path, item, x, y) {
        const point = item.mapToItem(keys, x, y);
        const items = [];
        if (path !== Gallery.currentPath) items.push({ text: "Show", action: () => Gallery.showItem(Gallery.viewing, path) });
        items.push(
            { text: Gallery.isFavourite(path) ? "Remove from favourites" : "Add to favourites", action: () => Gallery.toggleFavourite(path) },
            { separator: true },
            { text: "Use as wallpaper", action: () => Gallery.useAsWallpaper(path) },
            { text: "Show in Files", action: () => Gallery.showInFiles(path) }
        );
        if (path === Gallery.currentPath && !isVideo) {
            items.push({ separator: true }, { text: "Slideshow: " + Gallery.slideSeconds + " seconds each", action: () => Gallery.cycleSlideSeconds() });
        }
        menu = { items: items, x: point.x, y: point.y };
    }

    Timer {
        id: slideTimer
        interval: Gallery.slideSeconds * 1000
        repeat: true
        running: root.slideshow && !root.isVideo && root.current !== null
        onTriggered: Gallery.step(1)
    }

    Timer {
        id: chromeSleep
        interval: 2500
        onTriggered: root.chromeAwake = false
    }

    Connections {
        target: root.video
        // A slideshow carries on once a video in it has played.
        function onFinished() { if (root.slideshow) Gallery.step(1); }
    }

    component Label: UiText {
        color: Theme.ink
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const shift = event.modifiers & Qt.ShiftModifier;
            if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                root.searching = true;
                root.sidebarShown = true;
                if (Gallery.viewing === "library") Gallery.show(Gallery.source);
                searchField.focusField();
            } else if (event.key === Qt.Key_Escape) {
                if (root.menu) root.menu = null;
                else if (root.immersive) root.toggleFullscreen();
                else if (root.searching) {
                    root.searching = false;
                    searchField.text = "";
                } else Gallery.windowOpen = false;
            } else if (event.key === Qt.Key_Space) {
                root.togglePlayback();
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                const forward = event.key === Qt.Key_Right;
                if (shift && root.video) root.video.seekBy(forward ? 5 : -5);
                else root.goBy(forward ? 1 : -1);
            } else if (event.key === Qt.Key_Home && Gallery.sourcePaths.length) {
                Gallery.currentPath = Gallery.sourcePaths[0];
            } else if (event.key === Qt.Key_End && Gallery.sourcePaths.length) {
                Gallery.currentPath = Gallery.sourcePaths[Gallery.sourcePaths.length - 1];
            } else if (event.key === Qt.Key_F || event.key === Qt.Key_F11) {
                root.toggleFullscreen();
            } else if (event.key === Qt.Key_R && !root.isVideo) {
                root.turnBy(shift ? -90 : 90);
            } else if ((event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) && !root.isVideo) {
                root.zoomTo(root.zoom * 1.25);
            } else if (event.key === Qt.Key_Minus && !root.isVideo) {
                root.zoomTo(root.zoom / 1.25);
            } else if (event.key === Qt.Key_0 && !root.isVideo) {
                root.zoomTo(1);
            } else {
                return;
            }
            event.accepted = true;
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---------- the list ----------

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 300
                visible: root.sidebarVisible
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.sidebarTop }
                    GradientStop { position: 1; color: Theme.sidebarBottom }
                }

                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: Theme.divider
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 1
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.margins: Theme.space2
                        Layout.topMargin: Theme.space3
                        spacing: Theme.space1

                        BarButton {
                            glyph: Gallery.viewing === "library" ? "go-previous-symbolic" : "system-search-symbolic"
                            label: Gallery.viewing === "library" ? "Back to the list" : "Search"
                            active: root.searching
                            onClicked: {
                                if (Gallery.viewing === "library") {
                                    Gallery.show(Gallery.source || "folder");
                                    return;
                                }
                                root.searching = !root.searching;
                                searchField.text = "";
                                if (root.searching) searchField.focusField();
                                else keys.forceActiveFocus();
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            DragHandler {
                                target: null
                                onActiveChanged: if (active) root.startMove(this.parent)
                            }

                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: Gallery.titleOf(Gallery.viewing)
                                font.pixelSize: Theme.labelSize
                                font.weight: Theme.headingWeight
                            }

                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.listSummary
                                color: Theme.inkFaint
                                font.pixelSize: Theme.hintSize
                            }
                        }

                        BarButton {
                            glyph: "view-list-bullet-symbolic"
                            label: "Favourites and places"
                            active: Gallery.viewing === "library"
                            onClicked: {
                                root.searching = false;
                                searchField.text = "";
                                Gallery.show(Gallery.viewing === "library" ? (Gallery.source || "folder") : "library");
                            }
                        }
                    }

                    FieldBox {
                        id: searchField
                        Layout.fillWidth: true
                        Layout.leftMargin: Theme.space3
                        Layout.rightMargin: Theme.space3
                        Layout.bottomMargin: Theme.space2
                        implicitHeight: 32
                        visible: root.searching && Gallery.viewing !== "library"
                        placeholder: "Search " + Gallery.titleOf(Gallery.viewing)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.divider
                    }

                    // ---- thumbnails ----

                    GridView {
                        id: thumbGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Gallery.viewing !== "library"
                        clip: true
                        leftMargin: Theme.space2
                        rightMargin: Theme.space2
                        topMargin: Theme.space2
                        bottomMargin: Theme.space2
                        cellWidth: Math.floor((width - Theme.space2 * 2) / 3)
                        cellHeight: cellWidth
                        boundsBehavior: Flickable.StopAtBounds
                        cacheBuffer: 400
                        model: root.shownPaths

                        WheelScroll { flickable: thumbGrid; step: 180 }

                        delegate: Item {
                            id: thumb
                            required property string modelData
                            readonly property var item: Gallery.itemFor(modelData)
                            readonly property bool current: modelData === Gallery.currentPath

                            width: thumbGrid.cellWidth
                            height: thumbGrid.cellHeight

                            HoverHandler { id: thumbHover }

                            ClippingRectangle {
                                id: thumbFrame
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: Theme.radiusRow
                                color: Theme.control

                                Glyph {
                                    anchors.centerIn: parent
                                    visible: thumbImage.status !== Image.Ready
                                    name: thumb.item.kind === "video" ? "video-x-generic-symbolic" : "image-x-generic-symbolic"
                                    implicitSize: 20
                                    tint: Theme.inkFaint
                                }

                                Image {
                                    id: thumbImage
                                    anchors.fill: parent
                                    source: Gallery.thumbUrl(thumb.modelData)
                                    sourceSize: Qt.size(thumbFrame.width * 2, thumbFrame.height * 2)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    autoTransform: true
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Theme.durationBase; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    color: "#ffffff"
                                    opacity: thumbHover.hovered && !thumb.current ? 0.08 : 0
                                }

                                // A video's length, in the corner.
                                Rectangle {
                                    visible: thumb.item.kind === "video"
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 5
                                    width: lengthRow.implicitWidth + 10
                                    height: 18
                                    radius: 9
                                    color: "#a6000000"

                                    Row {
                                        id: lengthRow
                                        anchors.centerIn: parent
                                        spacing: 3

                                        Glyph {
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: "media-playback-start-symbolic"
                                            implicitSize: 9
                                            tint: "#ffffff"
                                        }

                                        UiText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: thumb.item.duration > 0
                                            text: root.clock(thumb.item.duration)
                                            color: "#ffffff"
                                            font.pixelSize: 10
                                            font.features: { "tnum": 1 }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: Gallery.isFavourite(thumb.modelData)
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 5
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: "#a6000000"

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: "starred-symbolic"
                                        implicitSize: 10
                                        tint: "#ffffff"
                                    }
                                }
                            }

                            // The one shown, ringed.
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                visible: thumb.current
                                radius: Theme.radiusRow + 2
                                color: "transparent"
                                border.color: Theme.ink
                                border.width: 2
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: event => {
                                    if (event.button === Qt.RightButton) {
                                        root.itemMenu(thumb.modelData, thumb, event.x, event.y);
                                        return;
                                    }
                                    Gallery.showItem(Gallery.viewing, thumb.modelData);
                                    keys.forceActiveFocus();
                                }
                            }
                        }

                        Label {
                            anchors.centerIn: parent
                            width: parent.width - Theme.space6 * 2
                            visible: thumbGrid.count === 0
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: Theme.inkMuted
                            text: root.query ? "Nothing here matches \"" + searchField.text.trim() + "\"."
                                : Gallery.viewing === "favourites" ? "No favourites yet. Press the star while a photo or video shows to keep it here."
                                : "No photos or videos in this folder."
                        }
                    }

                    // ---- the Library: the folder, Favourites and the usual places ----

                    ListView {
                        id: libraryList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Gallery.viewing === "library"
                        clip: true
                        topMargin: Theme.space1
                        boundsBehavior: Flickable.StopAtBounds
                        model: (Gallery.folderPath ? [{ id: "folder", name: Gallery.folderName, glyph: "folder-symbolic" }] : [])
                            .concat([{ id: "favourites", name: "Favourites", glyph: "starred-symbolic" }], Gallery.places)

                        WheelScroll { flickable: libraryList; step: 124 }

                        delegate: Item {
                            id: placeRow
                            required property var modelData
                            readonly property bool isPlace: modelData.id.startsWith("place:")
                            readonly property string subtitle: isPlace ? modelData.id.slice(6).replace(Gallery.home, "~")
                                : Gallery.countOf(Gallery.pathsOf(modelData.id))

                            width: libraryList.width
                            height: 56

                            HoverHandler { id: placeHover }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space2
                                anchors.rightMargin: Theme.space2
                                radius: Theme.radiusCard
                                color: placeHover.hovered ? Theme.hoverRow : "transparent"
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: Gallery.show(placeRow.modelData.id)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space4
                                anchors.rightMargin: Theme.space4
                                spacing: Theme.space3

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    radius: Theme.radiusRow
                                    color: Theme.control

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: placeRow.modelData.glyph
                                        implicitSize: 18
                                        tint: placeRow.modelData.id === "favourites" ? Theme.ink : Theme.inkMuted
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Label {
                                        Layout.fillWidth: true
                                        text: placeRow.modelData.name
                                        font.weight: Theme.headingWeight
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        text: placeRow.subtitle
                                        color: Theme.inkMuted
                                        font.pixelSize: Theme.hintSize
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------- what's shown ----------

            Rectangle {
                id: pane
                Layout.fillWidth: true
                Layout.fillHeight: true
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.paneTop }
                    GradientStop { position: 1; color: Theme.paneBottom }
                }

                // Full screen is black, as a picture is best seen.
                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                    opacity: root.immersive ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.durationBase; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                }

                // The window has no title bar (hyprland.lua): its top moves it.
                Item {
                    anchors.top: parent.top
                    width: parent.width
                    height: 56
                    visible: !root.immersive

                    DragHandler {
                        target: null
                        onActiveChanged: if (active) root.startMove(this.parent)
                    }
                }

                // ---- the picture or video ----

                Item {
                    id: stage
                    anchors.top: parent.top
                    anchors.topMargin: root.immersive ? 0 : 56
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: root.immersive ? 0 : Theme.space6
                    anchors.rightMargin: root.immersive ? 0 : Theme.space6
                    anchors.bottom: root.immersive ? parent.bottom : chrome.top
                    anchors.bottomMargin: root.immersive ? 0 : Theme.space4

                    Column {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - Theme.space6 * 2, 320)
                        visible: !root.current
                        spacing: Theme.space3

                        Glyph {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: "image-x-generic-symbolic"
                            implicitSize: 48
                            tint: Theme.inkFaint
                        }

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: Theme.inkMuted
                            text: "Open a photo or video, or pick one from the list."
                        }
                    }

                    // Pictures: fitted to the window at zoom 1, larger past it, dragged about.
                    Flickable {
                        id: photoView
                        anchors.fill: parent
                        visible: root.current !== null && !root.isVideo
                        clip: true
                        interactive: root.zoom > 1.001
                        boundsBehavior: Flickable.StopAtBounds

                        readonly property bool animated: /\.(gif|webp)$/i.test(Gallery.currentPath)
                        readonly property Image shown: animated ? animatedPhoto : photo
                        readonly property real naturalWidth: shown.status === Image.Ready ? shown.implicitWidth : 0
                        readonly property real naturalHeight: shown.status === Image.Ready ? shown.implicitHeight : 0
                        readonly property bool sideways: root.turn % 180 === 90
                        readonly property real boxWidth: sideways ? naturalHeight : naturalWidth
                        readonly property real boxHeight: sideways ? naturalWidth : naturalHeight
                        // Never larger than the picture's own pixels when fitted: small ones stay sharp.
                        readonly property real fit: boxWidth > 0 && boxHeight > 0 ? Math.min(1, width / boxWidth, height / boxHeight) : 1
                        readonly property real scaleNow: fit * root.zoom
                        // Up to eight times the picture's own pixels.
                        readonly property real maxZoom: Math.max(1, 8 / fit)

                        contentWidth: Math.max(width, boxWidth * scaleNow)
                        contentHeight: Math.max(height, boxHeight * scaleNow)

                        ClippingRectangle {
                            id: photoFrame
                            width: photoView.boxWidth * photoView.scaleNow
                            height: photoView.boxHeight * photoView.scaleNow
                            x: (photoView.contentWidth - width) / 2
                            y: (photoView.contentHeight - height) / 2
                            radius: root.immersive || root.zoom > 1.001 ? 0 : Theme.radiusLg
                            color: "transparent"
                            opacity: photoView.shown.status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.durationBase; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOut } }

                            Image {
                                id: photo
                                anchors.centerIn: parent
                                width: photoView.naturalWidth * photoView.scaleNow
                                height: photoView.naturalHeight * photoView.scaleNow
                                rotation: root.turn
                                visible: !photoView.animated
                                source: root.current && !root.isVideo && !photoView.animated ? Gallery.displayUrl(Gallery.currentPath) : ""
                                asynchronous: true
                                autoTransform: true
                                cache: false
                                smooth: true
                                mipmap: true
                            }

                            AnimatedImage {
                                id: animatedPhoto
                                anchors.centerIn: parent
                                width: photoView.naturalWidth * photoView.scaleNow
                                height: photoView.naturalHeight * photoView.scaleNow
                                rotation: root.turn
                                visible: photoView.animated
                                source: root.current && photoView.animated ? Gallery.fileUrl(Gallery.currentPath) : ""
                                asynchronous: true
                                cache: false
                                smooth: true
                            }
                        }

                        MouseArea {
                            width: photoView.contentWidth
                            height: photoView.contentHeight
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: !root.chromeShown ? Qt.BlankCursor : photoView.interactive ? (photoView.moving ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                            onDoubleClicked: event => root.toggleZoom(event.x - photoView.contentX, event.y - photoView.contentY)
                            onClicked: event => {
                                if (event.button === Qt.RightButton && root.current) root.itemMenu(Gallery.currentPath, this, event.x, event.y);
                                else if (root.immersive) root.pokeChrome();
                            }
                            onWheel: event => {
                                const notches = event.angleDelta.y / 120;
                                if (notches !== 0) root.zoomTo(root.zoom * Math.pow(1.2, notches), event.x - photoView.contentX, event.y - photoView.contentY);
                            }
                        }
                    }

                    Label {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - Theme.space6 * 2, 360)
                        visible: root.current !== null && !root.isVideo && photoView.shown.status !== Image.Ready
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        color: Theme.inkMuted
                        text: photoView.shown.status === Image.Error ? "This picture can't be shown."
                            : root.current && root.current.kind === "converted" && root.current.preview === undefined ? "Getting this picture ready…"
                            : root.current && root.current.kind === "converted" && !root.current.preview ? "This picture can't be shown."
                            : ""
                    }

                    // Videos: fitted to the window, their own size known once they start.
                    ClippingRectangle {
                        id: videoFrame
                        visible: root.isVideo && !root.videoMissing
                        readonly property real naturalWidth: (root.video && root.video.frameWidth) || (root.current && root.current.width) || 16
                        readonly property real naturalHeight: (root.video && root.video.frameHeight) || (root.current && root.current.height) || 9
                        readonly property real fit: Math.min(stage.width / naturalWidth, stage.height / naturalHeight)
                        anchors.centerIn: parent
                        width: naturalWidth * fit
                        height: naturalHeight * fit
                        radius: root.immersive ? 0 : Theme.radiusLg
                        color: "#000000"

                        Loader {
                            id: videoLoader
                            anchors.fill: parent
                            active: root.isVideo
                            source: Qt.resolvedUrl("GalleryVideo.qml")
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: event => {
                                if (event.button === Qt.RightButton) root.itemMenu(Gallery.currentPath, this, event.x, event.y);
                                else root.togglePlayback();
                                root.pokeChrome();
                            }
                            onDoubleClicked: root.toggleFullscreen()
                        }

                        Label {
                            anchors.centerIn: parent
                            width: parent.width - Theme.space6 * 2
                            visible: root.video !== null && root.video.errorText !== ""
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: "#ffffff"
                            text: "This video can't be played.\n" + (root.video ? root.video.errorText : "")
                        }
                    }

                    // Without Qt's multimedia module, videos say what they need.
                    Column {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - Theme.space6 * 2, 340)
                        visible: root.videoMissing
                        spacing: Theme.space4

                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: Theme.inkMuted
                            text: "Videos need Qt Multimedia, which isn't installed. Install it, then open the Gallery again."
                        }

                        PillButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Install Qt Multimedia"
                            onClicked: Quickshell.execDetached(["pkexec", "pacman", "-S", "--needed", "--noconfirm", "qt6-multimedia", "qt6-multimedia-ffmpeg"])
                        }
                    }
                }

                // ---- the name, the details and the controls ----

                // Full screen: a shade under the controls, so they read over any picture.
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: chrome.height + Theme.space9 * 2
                    visible: root.immersive
                    opacity: root.chromeShown ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.durationBase; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#00000000" }
                        GradientStop { position: 1; color: "#cc000000" }
                    }
                }

                ColumnLayout {
                    id: chrome
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: Theme.space6
                    anchors.bottomMargin: Theme.space5
                    spacing: 0
                    opacity: root.chromeShown ? 1 : 0
                    enabled: root.chromeShown
                    Behavior on opacity { NumberAnimation { duration: Theme.durationBase; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.ease } }

                    HoverHandler { id: chromeHover }

                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.current ? Gallery.fileName(Gallery.currentPath) : "Nothing shown"
                        color: root.immersive ? "#ffffff" : Theme.ink
                        font.pixelSize: Theme.labelSize
                        font.weight: Theme.headingWeight
                    }

                    Label {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        horizontalAlignment: Text.AlignHCenter
                        text: root.details || " "
                        color: root.immersive ? "#c8ffffff" : Theme.inkMuted
                        font.pixelSize: Theme.hintSize
                        font.features: { "tnum": 1 }
                    }

                    // A video's place in it: drag or click along the bar.
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space3
                        spacing: Theme.space3
                        visible: root.isVideo && root.video !== null

                        Label {
                            text: root.clock(root.video ? root.video.position / 1000 : 0)
                            color: root.immersive ? "#c8ffffff" : Theme.inkMuted
                            font.pixelSize: Theme.hintSize
                            font.features: { "tnum": 1 }
                        }

                        SliderBar {
                            Layout.fillWidth: true
                            enabled: root.video !== null && root.video.seekable
                            value: root.video && root.video.duration > 0 ? root.video.position / root.video.duration : 0
                            onMoved: value => { if (root.video) root.video.seekTo(value * root.video.duration); }
                        }

                        Label {
                            text: "-" + root.clock(root.video ? (root.video.duration - root.video.position) / 1000 : 0)
                            color: root.immersive ? "#c8ffffff" : Theme.inkMuted
                            font.pixelSize: Theme.hintSize
                            font.features: { "tnum": 1 }
                        }
                    }

                    // The transport in the middle, as Music's; the rest either side of it.
                    Item {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.space4
                        implicitHeight: 52

                        RowLayout {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.space1

                            BarButton {
                                visible: !root.immersive && root.width >= 720
                                glyph: "sidebar-show-symbolic"
                                label: root.sidebarShown ? "Hide the list" : "Show the list"
                                active: root.sidebarShown
                                onClicked: root.sidebarShown = !root.sidebarShown
                            }

                            BarButton {
                                glyph: Gallery.isFavourite(Gallery.currentPath) ? "starred-symbolic" : "emblem-favorite-symbolic"
                                label: Gallery.isFavourite(Gallery.currentPath) ? "Remove from favourites" : "Add to favourites"
                                active: Gallery.isFavourite(Gallery.currentPath)
                                enabled: root.current !== null
                                opacity: enabled ? 1 : 0.4
                                onClicked: Gallery.toggleFavourite(Gallery.currentPath)
                            }

                            BarButton {
                                visible: !root.isVideo
                                glyph: "object-rotate-right-symbolic"
                                label: "Turn right"
                                enabled: root.current !== null
                                opacity: enabled ? 1 : 0.4
                                onClicked: root.turnBy(90)
                            }

                            BarButton {
                                visible: !root.isVideo
                                glyph: root.zoom > 1.001 ? "zoom-fit-best-symbolic" : "zoom-in-symbolic"
                                label: root.zoom > 1.001 ? "Fit to the window" : "Zoom in"
                                active: root.zoom > 1.001
                                enabled: root.current !== null
                                opacity: enabled ? 1 : 0.4
                                onClicked: root.toggleZoom()
                            }
                        }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: Theme.space5

                            RoundButton {
                                glyph: "media-skip-backward-symbolic"
                                label: "Previous"
                                enabled: Gallery.sourcePaths.length > 1
                                onClicked: root.goBy(-1)
                            }

                            RoundButton {
                                implicitWidth: 52
                                implicitHeight: 52
                                primary: true
                                enabled: root.current !== null
                                readonly property bool going: root.isVideo ? root.video !== null && root.video.playing : root.slideshow
                                glyph: going ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                                label: root.isVideo ? (going ? "Pause" : "Play") : (going ? "Stop the slideshow" : "Play a slideshow")
                                onClicked: root.togglePlayback()
                            }

                            RoundButton {
                                glyph: "media-skip-forward-symbolic"
                                label: "Next"
                                enabled: Gallery.sourcePaths.length > 1
                                onClicked: root.goBy(1)
                            }
                        }

                        RowLayout {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.space1

                            BarButton {
                                visible: root.isVideo
                                glyph: Gallery.muted || Gallery.volume === 0 ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                                label: Gallery.muted ? "Unmute" : "Mute"
                                onClicked: Gallery.toggleMuted()
                            }

                            SliderBar {
                                visible: root.isVideo && root.width >= 760
                                Layout.preferredWidth: 90
                                value: Gallery.muted ? 0 : Gallery.volume
                                onMoved: value => Gallery.setVolume(value)
                            }

                            BarButton {
                                glyph: "view-more-symbolic"
                                label: "More"
                                enabled: root.current !== null
                                opacity: enabled ? 1 : 0.4
                                onClicked: root.itemMenu(Gallery.currentPath, this, 0, height)
                            }

                            BarButton {
                                glyph: root.immersive ? "view-restore-symbolic" : "view-fullscreen-symbolic"
                                label: root.immersive ? "Leave full screen" : "Full screen"
                                active: root.immersive
                                onClicked: root.toggleFullscreen()
                            }
                        }
                    }
                }

                BarButton {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: Theme.space3
                    implicitWidth: 28
                    implicitHeight: 28
                    round: true
                    visible: !root.immersive
                    glyph: "window-close-symbolic"
                    label: "Close"
                    onClicked: Gallery.windowOpen = false
                }

                // Full screen: the pointer moving wakes the controls, and it hides with them.
                HoverHandler {
                    enabled: root.immersive
                    cursorShape: root.chromeShown ? Qt.ArrowCursor : Qt.BlankCursor
                    onPointChanged: root.pokeChrome()
                }
            }
        }

        // ---------- the right-click menu ----------

        Item {
            anchors.fill: parent
            visible: root.menu !== null
            z: 10

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onPressed: root.menu = null
            }

            Rectangle {
                width: 228
                height: menuColumn.implicitHeight + 5 * 2
                // Inside the window: to the left of the pointer near the right edge, above it near the bottom.
                x: root.menu ? Math.max(Theme.space2, Math.min(root.menu.x, parent.width - width - Theme.space2)) : 0
                y: root.menu ? (root.menu.y + height > parent.height - Theme.space2 ? Math.max(Theme.space2, root.menu.y - height) : root.menu.y) : 0
                radius: Theme.radiusCard
                color: Theme.raised
                border.color: Theme.border
                border.width: 1

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                }

                ColumnLayout {
                    id: menuColumn
                    x: 5
                    y: 5
                    width: parent.width - 5 * 2
                    spacing: 0

                    Repeater {
                        model: root.menu ? root.menu.items : []

                        Item {
                            id: menuItem
                            required property var modelData
                            readonly property bool usable: modelData.enabled !== false
                            Layout.fillWidth: true
                            implicitHeight: modelData.separator ? 9 : 30

                            Rectangle {
                                visible: menuItem.modelData.separator === true
                                anchors.verticalCenter: parent.verticalCenter
                                x: -5
                                width: parent.width + 10
                                height: 1
                                color: Theme.divider
                            }

                            Rectangle {
                                visible: !menuItem.modelData.separator
                                anchors.fill: parent
                                radius: Theme.radiusSm
                                color: itemMouse.containsMouse && menuItem.usable ? Theme.controlHover : "transparent"

                                Label {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.space2 + 2
                                    anchors.rightMargin: Theme.space2
                                    text: menuItem.modelData.text || ""
                                    opacity: menuItem.usable ? 1 : 0.45
                                }

                                MouseArea {
                                    id: itemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: menuItem.usable
                                    onClicked: {
                                        root.menu = null;
                                        menuItem.modelData.action();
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
