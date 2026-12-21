// SplitParser delivers decoded chunks. Bound the retained line before joining
// it, and limit work per callback even if a peer floods the socket.
function frame(tail, chunk) {
  if (chunk.length > 131072) return null
  const lines = []
  let start = 0
  for (;;) {
    const end = chunk.indexOf("\n", start)
    const size = (end < 0 ? chunk.length : end) - start
    if (tail.length + size > 65536) return null
    if (end < 0) return { lines, tail: tail + chunk.slice(start) }
    if (lines.length >= 64) return null
    lines.push(tail + chunk.slice(start, end))
    start = end + 1
    tail = ""
  }
}

function refusal(code) {
  switch (code) {
    case "not_worn": return "Put in an AirPod to change listening mode."
    case "not_supported": return "This setting is unavailable on these AirPods."
    case "not_connected": return "The AirPods disconnected."
    case "timeout": return "The AirPods did not respond."
    default: return "Pods refused the change."
  }
}

// Events can precede or follow a write reply. Only a matching reply
// completes the request, and only a state message updates the controls.
function decode(line, pending) {
  let data
  try {
    data = JSON.parse(line)
  } catch (error) {
    if (error instanceof SyntaxError) return null
    throw error
  }
  if (!data || typeof data !== "object" || Array.isArray(data)) return null
  if (data.event === "state" && data.id === undefined && pending?.op !== "subscribe")
    return { event: true, state: data.state }
  if (!pending || data.id !== pending.id || data.event !== undefined) return null
  if (data.ok === false && typeof data.error?.code === "string")
    return { error: refusal(data.error.code) }
  if (data.ok !== true) return null
  if (pending.op === "subscribe") return { state: data.state }
  if (data.result === "sent" || data.result === "confirmed") return { accepted: true }
  return null
}

if (typeof module !== "undefined") module.exports = { frame, decode }
