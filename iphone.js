// Runs in Scriptable. Only the small numeric snapshot crosses devices.
async function loadFuel() {
  const local = FileManager.local()
  const backup = local.joinPath(local.libraryDirectory(),"agent-fuel-cache.json")
  try {
    const cloud = FileManager.iCloud()
    const file = cloud.joinPath(cloud.documentsDirectory(), "Agent Fuel Data.json")
    await cloud.downloadFileFromiCloud(file)
    const raw = cloud.readString(file)
    const data = JSON.parse(raw)
    if (data.version!==1 || !Array.isArray(data.windows)) throw new Error("Waiting for Mac")
    try { local.writeString(backup,raw) } catch (_) {}
    return data
  } catch (_) {
    try { return JSON.parse(local.readString(backup)) } catch (_) { return null }
  }
}

function renderFuel(face) {
  const ctx = new DrawContext()
  ctx.size = new Size(face.width,face.height)
  // Tinted widgets can flatten an opaque bitmap into a single solid rectangle.
  // The ListWidget owns the background. Only the marks have alpha in this layer.
  ctx.opaque = false
  ctx.respectScreenScale = true
  for (const [kind,...args] of face.ops) {
    if (kind==="text") {
      const [text,x,y,w,size,color,weight,align] = args
      ctx.setFont(weight==="bold" ? Font.boldSystemFont(size) :
          weight==="semibold" ? Font.semiboldSystemFont(size) : Font.mediumSystemFont(size))
      ctx.setTextColor(new Color(color))
      if (align==="center") ctx.setTextAlignedCenter()
      else if (align==="right") ctx.setTextAlignedRight()
      else ctx.setTextAlignedLeft()
      ctx.drawTextInRect(text,new Rect(x,y-size*0.61,w,size*1.45))
    } else if (kind==="line") {
      const [points,stroke,color] = args
      const path = new Path()
      path.move(new Point(...points[0]))
      for (const p of points.slice(1)) path.addLine(new Point(...p))
      ctx.addPath(path)
      ctx.setStrokeColor(new Color(color))
      ctx.setLineWidth(stroke)
      ctx.strokePath()
    } else {
      const [x,y,r,color] = args
      ctx.setFillColor(new Color(color))
      ctx.fillEllipse(new Rect(x-r,y-r,r*2,r*2))
    }
  }
  return ctx.getImage()
}

const datum = await loadFuel()
const compact = config.widgetFamily==="small"
const now = Date.now()/1000
const large = !config.runsInWidget || ["large","extraLarge","extraLargePortrait"].includes(config.widgetFamily)
const face = fuelFace(datum,now,compact,large)
const widget = new ListWidget()
widget.setPadding(0,0,0,0)
widget.backgroundColor = new Color(face.bg)
widget.addSpacer()
const picture = widget.addImage(renderFuel(face))
picture.centerAlignImage()
picture.applyFittingContentMode()
widget.addSpacer()
const other = Object.values(datum?.extra || {}).flatMap(g=>g?.windows || [])
const next = [...(datum?.windows || []),...other].map(w=>w.reset).filter(t=>t>now)
widget.refreshAfterDate = new Date(1000*Math.min(now+600,...next))
Script.setWidget(widget)
if (!config.runsInWidget) await widget.presentLarge()
Script.complete()
