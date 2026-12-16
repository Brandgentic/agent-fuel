// Drawing commands are shared by the Mac desktop panel and the iPhone widget.
function fuelColor(left) {
  if (left <= 10) return "#FF625E"
  if (left <= 25) return "#FF993C"
  if (left <= 50) return "#F9D34C"
  return "#49E298"
}

function fuelFace(data, now, small, large=false) {
  const width = small ? 164 : 350
  const ink = "#F4F6F9", muted = "#B1BCCB", track = "#303B49"
  const bg = "#10161E", warn = "#F9D34C"
  const ops = []
  function text(value, x, y, w, size, color=ink, weight="medium", align="left") {
    ops.push(["text", String(value), x,y,w,size,color,weight,align])
  }
  function line(points, stroke, color) { ops.push(["line",points,stroke,color]) }
  function dot(x,y,r,color) { ops.push(["dot",x,y,r,color]) }
  function clock(t) {
    const d = new Date(t*1000)
    return (d.getHours()%12 || 12) + ":" + ("0"+d.getMinutes()).slice(-2) + (d.getHours()<12 ? " AM" : " PM")
  }
  function when(t, includeDay) {
    const day = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][new Date(t*1000).getDay()]
    return (includeDay ? day+" " : "")+clock(t)
  }
  function count(n) {
    for (const [div, suffix] of [[1e9,"B"],[1e6,"M"],[1e3,"K"]]) {
      if (n>=div) return Number((n/div).toFixed(2))+suffix
    }
    return String(n)
  }
  function gauge(x,y,r,value) {
    const color = fuelColor(value)
    const stroke = r>=40 ? 10 : r>=25 ? 7 : 4.5
    function point(frac) {
      const a = (135 + 270*frac)*Math.PI/180
      return [x+r*Math.cos(a), y+r*Math.sin(a)]
    }
    function arc(start, tint) {
      const points = []
      for (let i=0; i<=128; i++) points.push(point(start+(1-start)*i/128))
      line(points,stroke,tint)
      for (const p of [points[0],points[128]]) dot(p[0],p[1],stroke/2,tint)
    }
    arc(0,track)
    if (value>0) arc(1-value/100,color)
    const big = r>=40
    const display = value>0 && value<1 ? "<1" : Math.floor(value)
    const fontSize = r>=50 ? [30,35] : r>=40 ? [26,31] : r>=30 ? [16,19] : r>=25 ? [13,16] : r>=20 ? [12,14] : [10,11]
    text(display+"%",x-r,y-(big?7:1),2*r,fontSize[value>=100?0:1],color,"bold","center")
    if (big) text("LEFT",x-r,y+16,2*r,11,muted,"bold","center")
  }
  const labels = {300:"5-hour",1440:"Daily",10080:"Weekly"}
  const valid = data && data.version===1 && Array.isArray(data.windows)
  const windows = valid ? data.windows.filter(w=>labels[w.minutes] && w.reset>now && w.left>=0 && w.left<=100) : []
  const today = valid && !data.incomplete && now>=data.midnight && now<data.tomorrow
  const tokens = today ? count(data.tokens)+" tokens" : "Unavailable"
  const age = valid && data.observed ? now-data.observed : Infinity
  const stale = age > 3600
  const stamp = !Number.isFinite(age) ? "Waiting for data" : (stale ? "As of " : "Updated ")+when(data.observed,age>43200)
  const face = {width, height:164, bg, ops}
  if (valid && data.extra) {
    const extra = data.extra
    const item = (title, sub, source) => ({
      title, sub, observed:source?.observed || 0,
      windows:(source?.windows || []).filter(w=>labels[w.minutes] && w.reset>now && w.left>=0 && w.left<=100)
    })
    const primary = [item("Codex","",data),item("Claude","",extra.claude),item("Antigravity","Gemini",extra.gemini)]
    const secondary = ["Fable","Sonnet","Opus"].filter(m=>extra[m.toLowerCase()])
      .map(m=>item("Claude",m,extra[m.toLowerCase()]))
    const groups = [primary[0],primary[1],...secondary,primary[2]]
    function lowest(g) { return g.windows.slice().sort((a,b)=>a.left-b.left)[0] }
    function asOf(rows) {
      const dates = rows.filter(g=>g.observed && g.windows.length).map(g=>g.observed)
      if (!dates.length) return "Waiting"
      const stamp = Math.min(...dates)
      return now-stamp > 3600 ? "Stale · "+when(stamp,now-stamp>43200).replace(" AM","a").replace(" PM","p") : "As of "+clock(stamp)
    }
    const readings = primary.map(g=>({g,w:lowest(g)}))
    if (small) {
      const pick = readings.filter(o=>o.w).sort((a,b)=>a.w.left-b.w.left)[0]
      if (!pick) {
        text("Agent Fuel",0,34,164,17,ink,"bold","center")
        text("Awaiting limits",0,91,164,14,muted,"medium","center")
        return face
      }
      const {g,w} = pick
      text(g.sub || g.title,0,13,164,14,ink,"bold","center")
      text(asOf([g]),0,28,164,10.5,now-g.observed>3600?warn:muted,"medium","center")
      gauge(82,85,42,w.left)
      text(labels[w.minutes],0,119,164,12,muted,"semibold","center")
      text("Resets "+when(w.reset,true),0,142,164,12,ink,"medium","center")
      return face
    }
    if (!large) {
      text("Primary limits left",16,18,168,14,ink,"semibold")
      text(asOf(primary),174,18,159,12,asOf(primary).startsWith("Stale")?warn:muted,"medium","right")
      readings.forEach(({g,w},i)=>{
        const x = 63+i*112
        text(g.title,x-55,43,110,14,ink,"semibold","center")
        if (w) {
          gauge(x,88,28,w.left)
          const tag = g.sub ? g.sub+" · "+labels[w.minutes] : labels[w.minutes]
          text(tag,x-55,121,110,11,muted,"medium","center")
          text(when(w.reset,true),x-55,139,110,12,ink,"medium","center")
        } else {
          text("—",x-50,86,100,20,muted,"medium","center")
          text("Waiting",x-52,132,104,12,muted,"medium","center")
        }
      })
      return face
    }

    face.height = 368
    const intervals = groups.some(g=>g.windows.some(w=>w.minutes===1440)) ? [300,1440,10080] : [300,10080]
    const col = 224/intervals.length
    text("Quota left",16,14,100,15,ink,"bold")
    text(asOf(groups),16,30,105,10.5,asOf(groups).startsWith("Stale")?warn:muted,"medium")
    intervals.forEach((m,i)=>text(labels[m],115+col*i,22,col,13,muted,"semibold","center"))
    line([[16,40],[334,40]],1,track)
    const footer = 287
    const row = (footer-40)/groups.length
    groups.forEach((g,j)=>{
      const y=40+row*(j+.5)
      const old = now-g.observed>3600
      const title = g.title==="Claude" && g.sub ? g.sub : g.title
      const sub = g.title==="Claude" && g.sub ? "Claude" : g.sub
      text(title,16,y-8,100,15,ink,"semibold")
      text(!g.observed?"Waiting":sub || "As of "+clock(g.observed),16,y+10,99,11.5,old?warn:muted)
      if (sub && old && g.observed) dot(106,y-8,3,warn)
      intervals.forEach((m,i)=>{
        const x = 115+col*i
        const w = g.windows.find(w=>w.minutes===m)
        if (!w) {
          text("—",x,y,col,19,muted,"medium","center")
          return
        }
        const short = intervals.length===3
        const cx = x+(short ? col/2 : col/2-28)
        const r = Math.min(short?17:21,row*.4)
        gauge(cx,y+(short?-7:2),r,w.left)
        if (short) {
          text(when(w.reset,true).replace(" AM","a").replace(" PM","p"),x,y+17,col,10,muted,"medium","center")
        } else {
          const label = when(w.reset,true).split(" ")[0]
          text(label,cx+26,y-8,54,11.5,muted,"medium","center")
          text(clock(w.reset).replace(" ","").toLowerCase(),cx+25,y+8,56,12,ink,"semibold","center")
        }
      })
      if (j<groups.length-1) line([[16,y+row/2],[334,y+row/2]],.7,track)
    })
    line([[16,footer],[334,footer]],1,track)
    const ends = [171,255,334]
    text("Tokens today",16,footer+15,85,12,muted,"semibold")
    const columns = ["Cached","Uncached","Total"]
    columns.forEach((label,i)=>{
      text(label,ends[i]-73,footer+15,73,12,muted,"medium","right")
    })
    function tokenRow(label, y, total, cached) {
      const current = now>=data.midnight && now<data.tomorrow && Number.isSafeInteger(total) && total>=0
      const split = current && Number.isSafeInteger(cached) && cached>=0 && cached<=total
      const values = [split ? cached : null, split ? total-cached : null, current ? total : null]
      text(label,16,y,78,13,ink,"semibold")
      values.forEach((value,i)=>{
        text(value===null ? "—" : count(value),ends[i]-73,y,73,13,ink,"semibold","right")
      })
    }
    tokenRow("Codex",footer+37,today ? data.tokens : null,data.cachedTokens)
    tokenRow("Claude",footer+59,extra.claudeTokens,extra.claudeCachedTokens)
    return face
  }
  if (small) {
    const w = windows.slice().sort((a,b)=>a.left-b.left)[0]
    text(w ? "Codex · "+labels[w.minutes] : "Codex",4,17,156,14,ink,"bold","center")
    if (w) {
      gauge(82,86,46,w.left)
      if (stale) text("As of "+when(data.observed,age>43200),0,120,164,10,warn,"medium","center")
      text("Resets "+when(w.reset,true),2,145,160,12,muted,"medium","center")
    } else {
      text("Awaiting quota",0,71,164,15,muted,"medium","center")
      text(tokens,0,104,164,15,ink,"semibold","center")
    }
    return face
  }
  line([[18,15],[24,21],[18,27]],2.5,ink)
  line([[26,27],[34,27]],2.5,ink)
  text("Codex",42,21,85,17,ink,"bold")
  if (windows.length>1) text("remaining",99,21,80,14,muted,"medium")
  text(stamp,175,21,157,12.5,stale?warn:muted,"medium","right")
  if (windows.length===1) {
    const w = windows[0]
    gauge(78,98,51,w.left)
    text(labels[w.minutes]+" limit",151,56,185,19,ink,"semibold")
    text("Resets "+when(w.reset,true),151,79,190,14,muted)
    line([[151,98],[331,98]],1,track)
    text("Today on Mac",151,114,180,13,muted)
    text(tokens,151,136,184,19,ink,"semibold")
  } else {
    if (windows.length===0) {
      text(valid ? "Waiting for fresh limits" : "Waiting for sync",18,68,316,19,ink,"semibold")
      text(valid ? "Updates with your next Codex activity." : "Open Agent Fuel on your Mac.",18,94,316,14,muted)
    } else if (windows.length===2) {
      windows.forEach((w,i)=>{
        const x = 48+169*i
        gauge(x,84,30,w.left)
        text(labels[w.minutes],x+39,57,82,15,ink,"semibold")
        text("Resets "+when(w.reset,true).split(" ")[0],x+39,80,88,12,muted)
        text(clock(w.reset),x+39,97,84,13,ink)
      })
      line([[175,51],[175,107]],1,track)
    } else {
      windows.forEach((w,i)=>{
        const x = 64+111*i
        gauge(x,73,25,w.left)
        text(labels[w.minutes],x-52,102,104,12,ink,"semibold","center")
        text(when(w.reset,true),x-54,118,108,11,muted,"medium","center")
      })
    }
    line([[18,130],[332,130]],1,track)
    text("Today on Mac",18,146,102,13,muted)
    text(tokens,121,146,211,15,ink,"semibold","right")
  }
  return face
}
