// The picture restoration's preference and modes (qml/Veyra/PushClear.js). Run: node tests/js/push_clear_test.js
const assert = require("assert")
const C = require("./load.js").load("PushClear.js")
const off = C.read({})
assert.strictEqual(off.on, false)
for (const bad of ["", "[]", "nonsense", "null", "3", '{"on":1,"deblur":"100","light":1e9,"look":"x"}']) {
    const s = C.read({ pushPicture: bad })
    assert.strictEqual(s.on, false); assert.strictEqual(s.look, "none")
    for (const k of C.keys) assert.ok(s[k] >= 0 && s[k] <= 100)
}
for (const id of C.modeIds) {
    const s = C.withMode(off, id)
    assert.strictEqual(s.on, true)
    assert.strictEqual(C.modeOf(s), id)
    assert.strictEqual(C.modeOf(C.read({ pushPicture: C.text(s) })), id)
}
const auto = C.withMode(off, "auto")
assert.strictEqual(C.modeOf(C.withValue(auto, "light", 51)), "")
assert.strictEqual(C.withValue(auto, "light", 400).light, 100)
const miami = C.withLook(auto, "miami")
assert.strictEqual(miami.style, 70)
assert.strictEqual(C.modeOf(miami), "auto")
assert.strictEqual(C.withMode(miami, "night").look, "miami")
assert.strictEqual(C.withLook(miami, "gone").look, "none")
console.log("push_clear_test: ok")
