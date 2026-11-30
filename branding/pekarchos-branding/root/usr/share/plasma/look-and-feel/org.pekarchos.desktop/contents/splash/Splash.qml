import QtQuick

Rectangle {
    id: root
    color: "#070712"

    property int stage: 0

    onStageChanged: {
        if (stage >= 5)
            fadeOut.running = true
    }

    Image {
        anchors.fill: parent
        source: "file:///usr/share/pekarchos/wallpaper.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }

    Rectangle {
        anchors.fill: parent
        color: "#070712"
        opacity: 0.28
    }

    Image {
        id: logo
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(root.height * 0.04)
        source: "file:///usr/share/pekarchos/logo-full.png"
        width: Math.min(root.width, root.height) * 0.42
        height: width * (1024 / 900)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: true
    }

    Rectangle {
        id: track
        width: Math.min(root.width * 0.32, 420)
        height: 6
        radius: 3
        color: "#40ff2bd6"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(36, root.height * 0.10)

        Rectangle {
            id: bar
            width: track.width * Math.min(Math.max(root.stage, 0), 6) / 6
            height: parent.height
            radius: parent.radius
            color: "#ff2bd6"

            Behavior on width {
                NumberAnimation {
                    duration: 400
                    easing.type: Easing.InOutQuad
                }
            }
        }
    }

    OpacityAnimator {
        id: fadeOut
        running: false
        target: root
        from: 1
        to: 0
        duration: 400
        easing.type: Easing.InOutQuad
    }
}
