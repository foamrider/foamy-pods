const assert = require("node:assert/strict")
const test = require("node:test")
const { sample } = require("../preview/Fixture.js")
const { parse, allows, fields, bluetoothOutput } = require("../Model.js")
const { frame, decode } = require("../Protocol.js")

test("A3063 offers only reported modes and only allows adaptive adjustments in Adaptive", () => {
  const s = sample("pro")
  const device = parse(s)
  assert.equal(device.title, "AirPods Pro 3")
  assert.deepEqual(device.modes.map(m => m.value), ["off", "anc", "transparency", "adaptive"])
  assert.equal(device.lowest, 78, "case is not the earbud percentage")
  assert.equal(device.mode, "adaptive")
  assert.ok(allows(device, "adaptive_level", "100"))
  assert.ok(!allows(device, "adaptive_level", "101"))
  assert.ok(!allows(device, "noise", "cycle"))
  assert.ok(!allows(device, "microphone", "on"))
  s.supports_noise_off = false
  s.noise_mode = 1
  const anc = parse(s)
  assert.ok(!allows(anc, "noise", "off"))
  assert.ok(!allows(anc, "adaptive_level", "65"))
})

test("unavailable, zero and charging readings stay distinct, even without the link", () => {
  const s = sample("nearby")
  s.left.level = 0
  s.right.available = false
  const device = parse(s)
  assert.equal(device.lowest, 0)
  assert.equal(device.low, false)
  assert.equal(device.batteries[1].level, null)
  assert.equal(device.lid, "Lid open")
  assert.equal(device.connection, "Nearby")
  assert.ok(!allows(device, "microphone", "always"))
  assert.equal(parse(sample("disconnected")).lowest, null)
  assert.ok(parse(sample("basic")).low)
})

test("plain buds and Max have different controls and batteries", () => {
  const basic = parse(sample("basic"))
  assert.equal(basic.modes.length, 0)
  assert.equal(basic.conversation, null)
  assert.equal(basic.microphoneTitle, "Microphone · Recording")
  const live = parse({ ...sample("pro"), mic: "live" })
  assert.equal(live.microphoneTitle, "Microphone", "live uplink alone does not mean an app is recording")
  const max = parse(sample("max"))
  assert.deepEqual(max.batteries.map(b => b.part), ["headset"])
  assert.ok(!allows(max, "one_bud_anc", "true"))
  assert.ok(!allows(max, "ear_detection", "both"))
  assert.ok(allows(max, "ear_detection", "one"))
})

test("malformed status cannot reach the bar or enable a write", () => {
  for (const patch of [
    { schema_version: 2 }, { model_name: "<img src='file:///x'>" }, { supports_noise_off: 1 },
    { left: { ...sample("pro").left, level: 101 } }, { adaptive_noise_level: -1 },
    { noise_mode: 1.5 }, { ear_detection_behavior: 3 }, { microphone: null }, { mic_dictation: ["streaming"] }
  ]) assert.equal(parse({ ...sample("pro"), ...patch }), null, JSON.stringify(patch))
})

test("only an unambiguous Bluetooth playback device can receive audio", () => {
  const name = "Sam’s AirPods"
  const sink = { isSink: true, isStream: false, name: "bluez_output.AA_BB_CC_DD_EE_FF.1", description: name }
  const other = { ...sink, name: "bluez_output.00_11_22_33_44_66.1" }
  const unrelated = [
    { ...other, description: name + " Max" }, { ...sink, isStream: true },
    { ...sink, isSink: false }, { ...sink, name: "alsa_output.speakers" }
  ]
  const paired = { deviceName: name, address: "aa:bb:cc:dd:ee:ff", paired: true, connected: true }
  const namesake = { ...paired, address: "00:11:22:33:44:66" }
  assert.equal(bluetoothOutput([other], name, [paired]), null, "a pre-existing namesake cannot take playback")
  assert.equal(bluetoothOutput([...unrelated, sink], name, [paired]), sink)
  assert.equal(bluetoothOutput([sink], "Work: AirPods", [{ ...paired, name: "Work: AirPods" }]), sink)
  assert.equal(bluetoothOutput([sink, { ...sink, name: "bluez_output.AA_BB_CC_DD_EE_FF.2" }], name, [paired]), null)
  assert.equal(bluetoothOutput([sink, other], name, [paired, { ...namesake, deviceName: "Other", name }]), null)
  assert.equal(bluetoothOutput([other], name, [{ ...paired, connected: false }, namesake]), null)
  assert.equal(bluetoothOutput([sink], name, [{ ...paired, paired: false }]), null)
  assert.equal(bluetoothOutput([sink], name, [{ ...paired, connected: false }]), null)
  const malformed = { ...paired, address: "aa:bb:cc:dd:ee" }
  assert.equal(bluetoothOutput([{ ...sink, name: "bluez_output.AA_BB_CC_DD_EE.1" }], name, [malformed]), null)
  assert.equal(bluetoothOutput([sink], "", [{ ...paired, deviceName: "" }]), null)
  for (const device_name of [null, 1, " ", "bad\nname", "x".repeat(249)]) {
    const device = parse({ ...sample("pro"), device_name })
    assert.equal(device.outputName, "")
  }
})

test("partial frames, multiple replies and floods", () => {
  const first = frame("", '{"id":1')
  assert.deepEqual(frame(first.tail, '}\n{}\nmore'), { lines: ['{"id":1}', '{}'], tail: "more" })
  assert.equal(frame("x".repeat(65536), "x"), null)
  assert.equal(frame("", "{}\n".repeat(65)), null)
  const writing = { id: 8, op: "set" }
  assert.equal(decode('{"id":7,"ok":true,"result":"sent"}', writing), null)
  assert.equal(decode('{"id":8,"ok":true,"result":"other"}', writing), null)
  assert.equal(decode('{"event":"state","state":{}}', { id: 1, op: "subscribe" }), null)
  assert.equal(decode("{", writing), null)
})

test("bar defaults and translated labels agree with Omarchy", () => {
  const widget = require("../manifest.json").barWidget
  const en = require("../i18n/en.json")
  const no = require("../i18n/no.json")
  assert.deepEqual(fields, widget.schema)
  for (const field of fields) {
    assert.equal(widget.defaults[field.key], field.defaultValue)
    assert.ok(en[field.label])
  }
  assert.deepEqual(Object.keys(no).sort(), Object.keys(en).sort())
  for (const key of Object.keys(en)) {
    assert.ok(no[key].trim(), key)
    assert.deepEqual(no[key].match(/%\d+/g), key.match(/%\d+/g), key)
  }
})
