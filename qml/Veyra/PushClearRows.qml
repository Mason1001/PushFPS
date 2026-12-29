// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
//
// The picture restoration and colour pass (pipeline/PushPicture.h; rules and modes in PushClear.js): its
// switch, the ready modes, the looks, and a slider for each part under "adjust by hand".
import QtQuick
import QtQuick.Layouts
import "PushClear.js" as Clear

ColumnLayout {
    id: clear
    spacing: 0
    signal requestTuned()
    readonly property var now: Clear.read(veyra.preferences)
    function save(s) { veyra.setPreference("pushPicture", Clear.text(s)) }
    readonly property var parts: [
        { id: "deblur", label: qsTr("去模糊"), hint: qsTr("还原主机放大造成的模糊，不加白边") },
        { id: "chroma", label: qsTr("色彩清晰度"), hint: qsTr("让霓虹、招牌和红色物体的边缘清楚") },
        { id: "clean", label: qsTr("干净的天空"), hint: qsTr("去掉天空和暗处的色带与噪点") },
        { id: "stable", label: qsTr("稳定细节"), hint: qsTr("把每一帧和上一帧对齐后合在一起：远处不再闪烁，细节更多") },
        { id: "ripple", label: qsTr("去波纹"), hint: qsTr("抹平远处电线、招牌和树叶上的波纹与锯齿") },
        { id: "far", label: qsTr("远景通透"), hint: qsTr("去掉远处建筑和树上的薄雾") },
        { id: "light", label: qsTr("智能光线"), hint: qsTr("提亮暗处，同时保留云和太阳的细节，不是 HDR") },
        { id: "colour", label: qsTr("智能色彩"), hint: qsTr("加强蓝、绿、粉和霓虹，不动皮肤和路面") },
        { id: "temperature", both: true, label: qsTr("冷暖"), hint: qsTr("向左更冷，向右更暖，白色文字不变") },
        { id: "warmth", label: qsTr("降低热度"), hint: qsTr("减轻红、橙、黄，最多减一半，不会变灰") },
        { id: "white", label: qsTr("自动白平衡"), hint: qsTr("慢慢测量并去掉整体偏色，日落保持不变") },
        { id: "oled", label: qsTr("OLED 纯黑"), hint: qsTr("更深的黑色，暗部细节保留") }
    ]
    // One colour less or more, the rest left alone.
    readonly property var colours: [
        { id: "reds", both: true, label: qsTr("红色") }, { id: "oranges", both: true, label: qsTr("橙色") },
        { id: "yellows", both: true, label: qsTr("黄色") }, { id: "greens", both: true, label: qsTr("绿色") },
        { id: "blues", both: true, label: qsTr("蓝色") }, { id: "pinks", both: true, label: qsTr("粉色") }
    ]
    component Part: VRow {
        id: part
        required property var modelData
        Layout.fillWidth: true
        objectName: "pushfps-clear-" + modelData.id + "-row"
        label: modelData.label
        hint: modelData.hint || ""
        value: (modelData.both && clear.now[modelData.id] > 0 ? "+" : "") + clear.now[modelData.id] + "%"
        VSlider {
            objectName: "pushfps-clear-" + part.modelData.id
            implicitWidth: 130
            from: part.modelData.both ? -100 : 0; to: 100; stepSize: 5
            valueFromModel: true
            value: clear.now[part.modelData.id]
            center: part.modelData.both === true; resettable: part.modelData.both === true; defaultValue: 0
            live: false
            onMoved: v => clear.save(Clear.withValue(clear.now, part.modelData.id, v))
        }
    }
    VRow {
        objectName: "pushfps-clear-row"
        label: qsTr("超清画质")
        help: qsTr("还原主机画面丢失的清晰度，再调整光线和颜色。滤镜是用真实游戏画面训练的。只用于 SDR 画面")
        hint: clear.now.on ? qsTr("已开启") : qsTr("关闭")
        VSwitch {
            objectName: "pushfps-clear"
            checked: clear.now.on
            onToggled: checked => {
                const s = Clear.copy(clear.now)
                // Switched on for the first time there is nothing to switch on yet: the automatic mode.
                if (checked && Clear.keys.every(k => s[k] === 0)) { clear.save(Clear.withMode(s, "auto")); return }
                s.on = checked
                clear.save(s)
            }
        }
    }
    VRow {
        objectName: "pushfps-clear-mode-row"
        visible: clear.now.on
        label: qsTr("模式")
        hint: qsTr("自动：晚上自己提亮。自然：只还原清晰度，不改颜色")
        hintBelow: true
        VSeg {
            objectName: "pushfps-clear-mode"
            options: [{ id: "auto", label: qsTr("自动") }, { id: "day", label: qsTr("白天") },
                      { id: "night", label: qsTr("夜晚") }, { id: "natural", label: qsTr("自然") }]
            current: Clear.modeOf(clear.now)
            onPicked: id => clear.save(Clear.withMode(clear.now, id))
        }
    }
    VRow {
        objectName: "pushfps-clear-look-row"
        visible: clear.now.on
        label: qsTr("风格")
        hintBelow: true
        VSeg {
            objectName: "pushfps-clear-look"
            options: [{ id: "none", label: qsTr("无") }, { id: "miami", label: qsTr("迈阿密霓虹") },
                      { id: "cinema", label: qsTr("电影感") }, { id: "real", label: qsTr("写实") }]
            current: clear.now.look
            onPicked: id => clear.save(Clear.withLook(clear.now, id))
        }
    }
    VRow {
        objectName: "pushfps-clear-style-row"
        visible: clear.now.on && clear.now.look !== "none"
        label: qsTr("风格强度")
        value: clear.now.style + "%"
        VSlider {
            objectName: "pushfps-clear-style"
            implicitWidth: 150
            from: 0; to: 100; stepSize: 5
            valueFromModel: true
            value: clear.now.style
            live: false
            onMoved: v => clear.save(Clear.withValue(clear.now, "style", v))
        }
    }
    VSubGroup {
        objectName: "pushfps-clear-parts"
        Layout.fillWidth: true
        visible: clear.now.on
        label: qsTr("手动调整")
        count: clear.parts.length
        Repeater {
            model: clear.parts
            delegate: Part {}
        }
    }
    VSubGroup {
        objectName: "pushfps-clear-colours"
        Layout.fillWidth: true
        visible: clear.now.on
        label: qsTr("逐个颜色")
        count: clear.colours.length
        Repeater {
            model: clear.colours
            delegate: Part {}
        }
    }
    VRow {
        objectName: "pushfps-clear-tuned-row"
        label: qsTr("恢复最佳设置")
        hint: qsTr("一键回到为 GTA 6 调好的画质、颜色和补帧")
        VButton {
            objectName: "pushfps-clear-tuned"
            text: qsTr("恢复")
            onClicked: clear.requestTuned()
        }
    }
}
