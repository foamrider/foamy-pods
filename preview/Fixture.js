function sample(name) {
  const max = name === "max"
  const basic = name === "basic"
  const nearby = name === "nearby"
  const empty = name === "disconnected"
  const pro = !max && !basic
  return {
    schema_version: 1,
    connected: !nearby && !empty,
    model_name: max ? "AirPods Max 2" : basic ? "AirPods 4" : empty ? "" : "AirPods Pro 3",
    model_int: max ? 12 : basic ? 9 : 11,
    model_number: max ? "A3454" : basic ? "A3053" : "A3063",
    is_headset: max,
    is_pro_series: pro,
    left: { available: !empty, charging: nearby, level: basic ? 12 : 84, in_ear: !nearby },
    right: { available: !empty, charging: nearby, level: 78, in_ear: !nearby },
    case: { available: !empty && !basic, charging: true, level: 62 },
    headset: { available: max, charging: false, level: 57 },
    lid_state: nearby ? 0 : 2,
    supports_noise_control: !basic,
    supports_noise_off: true,
    supports_adaptive: !basic,
    supports_conversational_awareness: !basic,
    supports_one_bud_anc: pro,
    noise_mode: max ? 1 : basic ? 0 : 3,
    adaptive_noise_level: 65,
    conversational_awareness: true,
    one_bud_anc_mode: false,
    ear_detection_behavior: 0,
    microphone: "auto",
    mic: basic ? "recording" : "ready",
    mic_dictation: "off"
  }
}

if (typeof module !== "undefined") module.exports = { sample }
