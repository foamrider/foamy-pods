// Neither Bluetooth names nor daemon error text reach a host tooltip.
var fields = [
  { key: "hideWhenDisconnected", type: "boolean", label: "Hide when disconnected", defaultValue: true },
  { key: "showBattery", type: "boolean", label: "Show battery in the bar", defaultValue: false }
]

var modes = [
  { value: "off", label: "Off", icon: "x" },
  { value: "anc", label: "Noise cancellation", icon: "volume-x" },
  { value: "transparency", label: "Transparency", icon: "volume-2" },
  { value: "adaptive", label: "Adaptive", icon: "activity" }
]
var ears = [
  { value: "one", label: "One out" },
  { value: "both", label: "Both out" },
  { value: "off", label: "Never" }
]
var microphones = [
  { value: "off", label: "Off" },
  { value: "auto", label: "Automatic" },
  { value: "always", label: "Always" }
]

function integer(n, max) {
  return Number.isInteger(n) && n >= 0 && n <= max
}

function flags(obj, keys) {
  return keys.every(key => typeof obj[key] === "boolean")
}

function battery(raw, part, label) {
  const bud = part === "left" || part === "right"
  if (!raw || !integer(raw.level, 100) || !flags(raw, ["available", "charging"])) return null
  if (bud && typeof raw.in_ear !== "boolean") return null
  return {
    part, label,
    level: raw.available ? raw.level : null,
    charging: raw.available && raw.charging,
    worn: bud && raw.in_ear,
    low: raw.available && !raw.charging && raw.level <= 20
  }
}

function validMicrophone(s) {
  return microphones.some(m => m.value === s.microphone) &&
    ["off", "idle", "blocked", "library_error", "unsupported", "failed", "stopping", "not_worn",
      "starting", "recording", "live", "ready", "no_audio_server"].includes(s.mic) &&
    ["off", "arming", "armed", "unavailable", "starting", "streaming", "stopping"].includes(s.mic_dictation)
}

function valid(s) {
  return s && s.schema_version === 1 && integer(s.model_int, 255) &&
    typeof s.model_name === "string" && s.model_name.length <= 64 && /^[A-Za-z0-9 ()-]*$/.test(s.model_name) &&
    integer(s.noise_mode, 3) && integer(s.adaptive_noise_level, 100) && integer(s.ear_detection_behavior, 2) &&
    integer(s.lid_state, 2) && validMicrophone(s) &&
    flags(s, ["connected", "is_headset", "is_pro_series", "supports_noise_control", "supports_noise_off",
      "supports_adaptive", "supports_conversational_awareness", "supports_one_bud_anc",
      "conversational_awareness", "one_bud_anc_mode"])
}

function listening(s) {
  if (!s.connected || !s.supports_noise_control) return []
  return modes.filter(m => (m.value !== "off" || s.supports_noise_off) &&
    (m.value !== "adaptive" || s.supports_adaptive))
}

function pauseOptions(s) {
  if (!s.connected || !s.model_int) return []
  if (!s.is_headset) return ears
  return [{ value: "one", label: "When removed" }, ears[2]]
}

function charge(s) {
  const batteries = s.is_headset ? [battery(s.headset, "headset", "Headphones")] : [
    battery(s.left, "left", "Left"), battery(s.right, "right", "Right"), battery(s.case, "case", "Case")
  ]
  if (batteries.includes(null)) return null
  const levels = batteries.filter(b => b.level !== null)
  const buds = levels.filter(b => b.part !== "case")
  return {
    batteries,
    connected: s.connected,
    hasReadings: levels.length > 0,
    connection: s.connected ? "Connected" : levels.length ? "Nearby" : "Disconnected",
    lowest: buds.length ? Math.min(...buds.map(b => b.level)) : null,
    low: buds.some(b => b.low),
    lid: !s.is_headset && !s.connected ? ["Lid open", "Lid closed", ""][s.lid_state] : ""
  }
}

function microphoneTitle(s) {
  if (s.mic === "recording" || s.mic_dictation === "streaming") return "Microphone · Recording"
  switch (s.mic) {
    case "blocked": return "Microphone · Blocked by headset profile"
    case "failed":
    case "library_error":
    case "no_audio_server":
    case "unsupported": return "Microphone · Unavailable"
    case "stopping": return "Microphone · Stopping…"
    default: return "Microphone"
  }
}

function outputName(name) {
  if (typeof name !== "string" || name.length > 248 || !name.trim() || /[\u0000-\u001f\u007f]/.test(name)) return ""
  return name
}

function parse(s) {
  if (!valid(s)) return null
  const power = charge(s)
  if (!power) return null
  const choices = listening(s)
  const active = choices.find(m => m.value === modes[s.noise_mode].value)
  return Object.assign(power, {
    outputName: s.connected ? outputName(s.device_name) : "",
    title: s.model_name || "AirPods",
    kind: s.is_headset ? "max" : s.is_pro_series ? "pro" : "buds",
    modes: choices,
    mode: active ? active.value : "",
    modeLabel: active ? active.label : "",
    level: s.adaptive_noise_level,
    conversation: s.connected && s.supports_conversational_awareness ? s.conversational_awareness : null,
    oneBud: s.connected && !s.is_headset && s.supports_one_bud_anc ? s.one_bud_anc_mode : null,
    ears: pauseOptions(s),
    ear: s.is_headset && s.ear_detection_behavior === 1 ? "one" : ears[s.ear_detection_behavior].value,
    microphones: s.connected && s.mic !== "unsupported" ? microphones : [],
    microphone: s.microphone,
    microphoneTitle: microphoneTitle(s)
  })
}

// Protocol 1 has no address. Include disconnected pairings when checking
// names so an already connected namesake cannot win while BlueZ catches up.
function pairedAddress(devices, name, overridden) {
  let match = null
  for (const device of devices) {
    if (!device?.paired || (device.deviceName !== name && device.name !== name)) continue
    if (match) return ""
    match = device
  }
  if (!match?.connected || overridden.includes(match.address) || !/^(?:[0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(match.address)) return ""
  return match.address.replace(/:/g, "_").toUpperCase()
}

function bluetoothOutput(nodes, name, devices, overridden = []) {
  if (!name) return null
  const address = pairedAddress(devices, name, overridden)
  if (!address) return null
  let match = null
  for (const node of nodes) {
    if (!node?.isSink || node.isStream || !node.name.startsWith("bluez_output." + address + ".")) continue
    if (match) return null
    match = node
  }
  return match
}

function allows(device, key, value) {
  if (!device || !device.connected || typeof value !== "string") return false
  switch (key) {
    case "noise": return device.modes.some(m => m.value === value)
    case "ear_detection": return device.ears.some(e => e.value === value)
    case "microphone": return device.microphones.some(m => m.value === value)
    case "adaptive_level": return device.mode === "adaptive" && /^(?:0|[1-9][0-9]?|100)$/.test(value)
    case "conversational_awareness": return device.conversation !== null && ["true", "false"].includes(value)
    case "one_bud_anc": return device.oneBud !== null && ["true", "false"].includes(value)
    default: return false
  }
}

if (typeof module !== "undefined") module.exports = { fields, parse, allows, bluetoothOutput }
