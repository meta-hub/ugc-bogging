const $ = id => document.getElementById(id)
const KEY = "bogging"
let saved = {}
try { saved = JSON.parse(localStorage.getItem(KEY)) || {} } catch { /* none, or not ours */ }
let config = null, values = {}, tab = "surface", which = "liquidmud", here = null, whichTyre = "road", fitted = null, on = true

const keep = () => localStorage.setItem(KEY, JSON.stringify(saved))
const start = id => {
    const [surface, field] = id.split(".")
    return field ? [...config.surfaces, ...config.tyres].find(s => s.id === surface)[field] : config.sliders.find(s => s.id === id).value
}
const text = (v, d) => `${+v.toFixed(2)}${d.unit ? " " + d.unit : ""}`

function slider(id, d) {
    const row = document.createElement("div"), head = document.createElement("div")
    const label = document.createElement("span"), out = document.createElement("output"), input = document.createElement("input")
    row.className = "slider"
    label.textContent = d.label
    Object.assign(input, { type: "range", min: d.min, max: d.max, step: d.step, value: values[id] })
    const show = () => {
        out.textContent = text(values[id], d)
        row.classList.toggle("changed", Math.abs(values[id] - start(id)) > 1e-6)
    }
    input.addEventListener("input", () => {
        values[id] = saved[id] = Number(input.value)
        keep()
        ugc.send({ act: "set", id, value: values[id] })
        show()
    })
    show()
    head.append(label, out)
    row.append(head, input)
    return row
}

function draw() {
    if (!config) return
    for (const b of document.querySelectorAll("nav button")) b.classList.toggle("on", b.dataset.tab === tab)
    const types = tab === "fitted"
    $("which").hidden = tab !== "surface" && !types
    $("which").replaceChildren(...(types ? config.tyres : config.surfaces).map(s => {
        const b = document.createElement("button")
        b.textContent = s.label
        b.dataset.id = s.id
        b.classList.toggle("on", s.id === (types ? whichTyre : which))
        b.classList.toggle("here", s.id === (types ? fitted : here))
        b.addEventListener("click", () => { if (types) whichTyre = s.id; else which = s.id; draw() })
        return b
    }))
    $("sliders").replaceChildren(...(types
        ? config.tyreSliders.map(d => slider(`${whichTyre}.${d.id}`, d))
        : tab === "surface"
        ? config.surfaceSliders.map(d => slider(`${which}.${d.id}`, d))
        : config.sliders.filter(d => d.group === tab).map(d => slider(d.id, d))))
    $("on").textContent = on ? "Turn off" : "Turn on"
}

function bar(id, part, label) {
    $(id).querySelector("b").style.width = `${Math.max(0, Math.min(1, part)) * 100}%`
    $(id).querySelector("output").textContent = label
}

const TYRES = {
    searching: "Looking for the tyre data...",
    missing: "Tyre data not found: grip can't change. Trying again soon.",
    none: "This ViceHook can't change grip.",
}

// Every value the script works with, as it has it now.
function why(s) {
    const w = s.why ?? {}, g = s.ground
    const n = (v, d = 2) => v === undefined || v === null ? "-" : v.toFixed(d)
    const rate = v => v === undefined ? "-" : `${v >= 0 ? "+" : ""}${(v * 100).toFixed(1)} %/s`
    return [
        ["Pedals", `gas ${n(s.gas)}, brake ${n(s.brake)}, used ${n(s.throttle)}`],
        ["Tyres", `${s.tyreName ?? "not known"} (${config?.tyres.find(x => x.id === s.fitted)?.label ?? "-"})`],
        ["Wheels now / wanted / car", `${n(w.wheels, 1)} / ${n(w.wanted, 1)} / ${n(s.along, 1)} m/s`],
        ["Wheels faster by", `${n(w.slip, 1)} m/s`],
        ["Ground lets them spin", `${n((w.loose ?? 0) * 100, 0)}%`],
        ["Ground with these tyres: grip, drag", g ? `${n(g.grip)}, ${n(g.drag)}` : "none"],
        ["Ground: deep, crawl, mud", g ? `${n(g.sink)}, ${n(g.crawl)}, ${n(g.mud)}` : "none"],
        ["Water over the wheels", `${n(s.pool?.deep)} m, ${n((s.pool?.liquid ?? 0) * 100, 0)}% liquid mud`],
        ["Water / ground height", s.pool?.by ? `${n(s.pool.height)} / ${n(s.pool.ground)} (${s.pool.by})` : "no water found"],
        ["Depth from wheelspin", rate(w.dig)],
        ["Depth from crawling", `${rate(w.crawl)} (settled ${n((w.settled ?? 0) * 100, 0)}%)`],
        ["Depth from rolling out", rate(w.climb)],
        ["Tyre mud", rate(w.mudRate)],
        ["Grip = ground x depth x mud", `${n(g?.grip)} x ${n(w.timesDepth)} x ${n(w.timesMud)} = ${n(w.gripWant)}`],
        ["Grip given to the game", `${n(s.gripSent)} (${s.records ?? "-"} tyre records)`],
        ["Rocking helps", `${n((s.rock ?? 0) * 100, 0)}% (hole's drag x ${n(w.timesRock)})`],
        ["Drag = ground + depth", `${n(g?.drag)} + ${n(w.depthDrag)} = ${n(w.dragWant)}`],
        ["Slowing the car now", `${n(s.slowing)} m/s2`],
        ["State", [s.stuck && "stuck", s.air && "in the air", s.water && "in water"].filter(Boolean).join(", ") || "rolling"],
        ["Frame", `${n(s.frame, 1)} ms`],
    ]
}

function read(s) {
    document.body.classList.toggle("stuck", !!s.stuck)
    $("read").hidden = !s.car
    $("wheels").hidden = $("why").hidden = !s.car
    $("speed").textContent = s.car ? `${Math.round(s.speed)} km/h` : ""
    $("note").textContent = !on ? "Off." : s.error ? "Script error: " + s.error : s.other ? "No car wheels on this: left alone." : !s.car ? "Drive a car." : TYRES[s.tyres] ?? (s.stuck ? "Stuck: it needs a tow or a winch." : "")
    if (!s.car) return void ($("surface").textContent = "Bogging")
    if (s.surface !== here || s.fitted !== fitted) {
        here = s.surface
        fitted = s.fitted
        for (const b of $("which").children) b.classList.toggle("here", b.dataset.id === (tab === "fitted" ? fitted : here))
    }
    $("surface").textContent = config?.surfaces.find(x => x.id === here)?.label ?? "No ground"
    const percent = v => `${Math.round(v * 100)}%`
    bar("depth", s.depth, percent(s.depth))
    bar("spin", s.spin, percent(s.spin))
    bar("mud", s.mud, percent(s.mud))
    bar("grip", s.grip, percent(s.grip))
    bar("drag", s.drag / 12, s.drag.toFixed(1))
    ;[...$("wheels").children].forEach((e, i) => { e.textContent = s.names[i] })
    $("why").replaceChildren(...why(s).flatMap(([k, v]) => {
        const a = document.createElement("dt"), b = document.createElement("dd")
        a.textContent = k
        b.textContent = v
        return [a, b]
    }))
}

for (const b of document.querySelectorAll("nav button")) b.addEventListener("click", () => { tab = b.dataset.tab; draw() })
const leave = () => ugc.send({ act: "leave" })
$("leave").addEventListener("click", leave)
$("hide").addEventListener("click", () => ugc.send({ act: "hide" }))
$("free").addEventListener("click", () => ugc.send({ act: "free" }))
$("on").addEventListener("click", () => { on = !on; ugc.send({ act: "on", on }); draw() })
$("reset").addEventListener("click", () => { saved = {}; keep(); ugc.send({ act: "reset" }) })
// Only a press that began here: the F4 that opened the sliders ends in the page.
let pressed = null
document.addEventListener("keydown", e => { if (!e.repeat) pressed = e.key })
document.addEventListener("keyup", e => {
    if (e.key === pressed && (e.key === "Escape" || e.key === "F4")) leave()
    pressed = null
})

ugc.onMessage(m => {
    if (m.surfaces) config = m
    if (m.values) values = m.values
    if (m.on !== undefined) on = m.on
    if (m.shown !== undefined) document.body.hidden = !m.shown
    if (m.focused !== undefined) {
        // Opened on the ground the car is on.
        if (m.focused && here) which = here
        if (m.focused && fitted) whichTyre = fitted
        document.body.classList.toggle("focused", m.focused)
    }
    if (m.surfaces || m.values || m.focused) draw()
    if (m.state) read(m.state)
})
ugc.send({ act: "ready", saved })
