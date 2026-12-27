"use strict"
// The window (settings) and the debug panel. What counts is in Lua: the page
// shows it, and sends what is changed.
const $ = id => document.getElementById(id)
const send = (act, more) => ugc.send({ act, ...more })

// An element: h("p.soft", { onclick }, "text", child, ...).
function h(what, props, ...inside) {
    const [tag, ...classes] = what.split(".")
    const e = document.createElement(tag)
    if (classes.length) e.className = classes.join(" ")
    for (const [k, v] of Object.entries(props ?? {})) {
        if (k in e && !k.includes("-")) e[k] = v
        else e.setAttribute(k, v)
    }
    e.append(...inside.flat().filter(x => x !== null && x !== undefined && x !== false))
    return e
}
const SVG = "http://www.w3.org/2000/svg"
function draw(what, attributes, ...inside) {
    const e = document.createElementNS(SVG, what)
    for (const [k, v] of Object.entries(attributes)) {
        if (k === "style") e.style.cssText = v // the page's policy refuses the attribute
        else e.setAttribute(k, v)
    }
    e.append(...inside)
    return e
}

let config = null, names = [], server = null, v = 0, admin = false, live = {}, edits = {}
let ground = { wet: 0, byRain: 0, rain: 0, held: false, games: 0 }, look = null, state = null
let focused = false, debug = false, page = "vehicles", chosen = {}, clip = null, full = true, search = "", adding = false, sure = false
let limits = {}, titles = {}, askedFor = null, navSign = null

// Values ----------------------------------------------------------------------

const canEdit = () => admin || live.rule === "own"
const may = id => admin || (live.rule === "own" && !config.adminOnly[id])
const value = id => id in edits && may(id) ? edits[id] : live[id]
const changes = () => Object.keys(edits).filter(may)
const plain = (x, d) => `${+Number(x).toFixed(2)}${d?.unit ? " " + d.unit : ""}`
const percent = x => `${Math.round(x * 100)}%`
const USES = { stock: "Stock", shared: "Shared", own: "Own" }

// "bandito=suv,bus=van" as [["bandito", "suv"], ...].
const pairsOf = text => text ? text.split(",").map(p => p.split("=")) : []

// The types there are: the game's, and those made here, which have a name.
const allTypes = () => config.types.filter(t => !t.custom || value("name." + t.id))
const typeName = t => t?.custom ? value("name." + t.id) || live["name." + t.id] || "Your own type" : t?.label

function shown(id, x) {
    if (id.startsWith("name.")) return x || "None"
    if (id === "addons") return `${pairsOf(x).length} vehicle${pairsOf(x).length === 1 ? "" : "s"}`
    if (id === "rule") return x === "own" ? "Each player" : "The server"
    if (id === "rain") return x ? "On" : "Off"
    return USES[x] ?? plain(x, limits[id])
}
function pageOf(id) {
    if (id === "rule") return "server"
    if (id === "rain" || id.endsWith(".rain") || config.rainSliders.some(d => d.id === id)) return "weather"
    if (id === "addons" || id.startsWith("name.") || id.startsWith("type.") || id.startsWith("t_")) return "vehicles"
    if (id.includes(".")) return config.surfaces.some(s => id.startsWith(s.id + ".")) ? "ground" : "tyres"
    return config.sliders.find(d => d.id === id)?.group === "dig" ? "dig" : "mud"
}

// Kept on this PC for each server: seen tells which push these were made after.
const KEY = "bogging"
function keep() {
    if (server) try { localStorage.setItem(`${KEY}:${server}`, JSON.stringify({ edits, seen: v })) } catch { /* not kept, then */ }
}
function kept(id) {
    try {
        const mine = JSON.parse(localStorage.getItem(`${KEY}:${id}`))
        if (mine) return mine
        // From before there was a server's half: one set for every server.
        const old = JSON.parse(localStorage.getItem(KEY))
        localStorage.removeItem(KEY)
        return { edits: old ?? {} }
    } catch {
        return { edits: {} }
    }
}

// `redraw` for what changes more than its own row.
function change(set, redraw) {
    for (const [id, x] of Object.entries(set)) {
        if (x === live[id]) delete edits[id]
        else edits[id] = x
    }
    send("set", { changes: set })
    keep()
    if (redraw) drawPage()
    drawFrame()
}

// Pieces ----------------------------------------------------------------------

// The same row, only to look at. x: nothing where it has no meaning.
function fixed(d, x) {
    const input = h("input", { type: "range", "aria-label": d.label, min: d.min, max: d.max, step: d.step, disabled: true })
    input.value = x ?? d.min
    return h("div.slider", null, h("div", null, h("span.soft", null, d.label), h("output.soft", null, x == null ? "Not used" : plain(x, d))), input)
}

function slider(id, d = limits[id], after) {
    const input = h("input", { type: "range", id: "v-" + id, min: d.min, max: d.max, step: d.step, disabled: !may(id) })
    const out = h("output"), back = h("button.tiny", { type: "button", disabled: !may(id), onclick: () => { change({ [id]: live[id] }); show() } })
    const row = h("div.slider", null, h("div", null, h("label", { htmlFor: input.id }, d.label), back, out), input)
    function show() {
        const x = value(id), other = x !== live[id]
        input.value = x
        out.textContent = plain(x, d)
        back.hidden = !other
        back.textContent = `${admin ? "Was" : "Server"} ${plain(live[id], d)}`
        row.classList.toggle("changed", other)
        after?.()
    }
    input.addEventListener("input", () => { change({ [id]: Number(input.value) }); show() })
    show()
    return row
}
const pick = (label, on, go, disabled) => h("button", { type: "button", "aria-pressed": String(on), onclick: go, disabled: !!disabled }, label)

function titleOf(id) {
    if (id === "rule") return "Who sets the values"
    if (id === "rain") return "Rain changes the ground"
    if (id === "addons") return "Vehicles moved to another type"
    return titles[id]?.() ?? id
}
function difference(id, undo) {
    return h("div.line", null, h("span.grow", null, titleOf(id)),
        h("span.num", null, h("span.soft", null, `${shown(id, live[id])} to `), h("b.hot", null, shown(id, value(id)))),
        undo && h("button.tiny", { type: "button", "aria-label": `Undo ${titleOf(id)}`, onclick: () => change({ [id]: live[id] }, true) }, "Undo"))
}

// Pages -----------------------------------------------------------------------

const PAGES = {
    server: "Server", vehicles: "Vehicles", ground: "Ground", tyres: "Tyres", dig: "Digging in", mud: "Mud and water", weather: "Weather", debug: "Debug",
}
const RULES = [
    ["server", "The server", "Everyone drives with the values you push. Players can look but not change them."],
    ["own", "Each player", "Players start from the server's values and can change their own. Only they feel the difference."],
]
const live2 = {} // parts of a page that change by themselves

const draws = {
    server() {
        live2.players = h("tbody")
        live2.past = h("div")
        const waiting = changes()
        const out = h("div.halves", null,
            h("div.stack", null, h("h2", null, "Who sets the values?"),
                RULES.map(([id, label, text]) => h("button.rule", { type: "button", "aria-pressed": String(value("rule") === id), onclick: () => change({ rule: id }, true) },
                    h("span", null, h("b", null, label), h("span.soft", null, text)))),
                h("h2", null, "Waiting to be pushed"),
                waiting.length ? h("div", null, waiting.map(id => difference(id, true))) : h("p.soft", null, "Nothing. Everyone has what you see here.")),
            h("div.stack", null, h("h2", null, "Players online"),
                h("table", null, h("thead", null, h("tr", null, ["Player", "Drives with", "Has push"].map(t => h("th", { scope: "col" }, t)))), live2.players),
                h("h2", null, "Past pushes"), live2.past))
        drawLook()
        return out
    },

    vehicles() {
        const types = allTypes(), there = id => types.some(t => t.id === id)
        if (!there(chosen.vehicles)) chosen.vehicles = there(state?.kind) ? state.kind : types[0].id
        const at = chosen.vehicles, added = Object.fromEntries(pairsOf(value("addons")).filter(([, to]) => there(to)))
        const inType = id => names.filter(n => !config.never[n.type] && (added[n.model] ?? n.type ?? "unlabelled") === id)
        const free = config.types.find(t => t.custom && !there(t.id))
        const type = config.types.find(t => t.id === at), uses = value("type." + at), locked = !canEdit(), mine = inType(at)
        const own = () => Object.fromEntries(config.typeSliders.map(d => [d.id, value(`t_${at}.${d.id}`)]))
        const copied = clip?.from === at && config.typeSliders.every(d => clip.values[d.id] === own()[d.id])
        const bike = at === "motorcycle"
        return [h("p.soft", null, "Choose which vehicles bog, and how badly. Boats, aircraft, trailers and bicycles are never affected."),
            h("div.beside", null,
                h("div.list", null, types.map(t => {
                    const u = value("type." + t.id)
                    const b = pick("", t.id === at, () => { chosen.vehicles = t.id; search = ""; adding = sure = false; drawPage() })
                    b.classList.toggle("here", t.id === state?.kind)
                    b.append(h("span.called", null, typeName(t)), h("span.soft.small", null, String(inType(t.id).length)), h(`span.tag.${u}`, null, USES[u]))
                    return b
                }),
                    !locked && h("button.sec.hot.new", { type: "button", disabled: !free, title: free ? "" : "You have as many as there's room for", onclick: () => make(free) }, "New type")),
                h("div.detail", null,
                    h("div.head", null, type.custom ? named(type, locked) : h("h2", null, type.label),
                        !locked && !bike && clip && clip.from !== at && h("button.sec.hot", { type: "button", onclick: () => change({ ["type." + at]: "own", ...Object.fromEntries(Object.entries(clip.values).map(([k, x]) => [`t_${at}.${k}`, x])) }, true) },
                            `Paste from ${typeName(config.types.find(t => t.id === clip.from))}`),
                        !locked && uses === "own" && h("button.sec", { type: "button", onclick: () => { clip = { from: at, values: own() }; drawPage() } }, copied ? "Copied" : "Copy values"),
                        !locked && type.custom && h("button.sec", { type: "button", onclick: () => { if (sure) unmake(type); else { sure = true; drawPage() } } }, sure ? "Really delete?" : "Delete")),
                    h("p.soft", null, at === "unlabelled" ? "Buses, trucks, buggies and others the game data gives no type. To move one, open the type you want it in and add it there."
                        : type.custom && !mine.length ? "No vehicles yet. Any vehicle that can bog can go in, whatever its type."
                        : mine.slice(0, 3).map(n => n.label).join(", ") + (mine.length > 3 ? ` and ${mine.length - 3} more` : "")),
                    !bike && at !== "unlabelled" && addons(type, added, locked),
                    h("div.seg", null, [["stock", "Stock"], ["shared", "Shared values"], ["own", "Own values"]].map(([id, label]) => pick(label, uses === id, () => change({ ["type." + at]: id }, true), locked || bike))),
                    h("p", null, bike ? "Bikes stay stock: the mod can only bog vehicles with four wheels so far."
                        : uses === "stock" ? "The mod leaves these alone: the game's own grip, no digging in."
                        : uses === "shared" ? "These use the Ground, Tyres and Digging in values as they are, so all are at 1." + (locked ? "" : " Choose Own values to change them.")
                        : "Each slider multiplies the shared values, so 1 x is the same as everyone else."),
                    // Shared is 1 for all of them; stock is none of it, so nothing to climb out of.
                    h("div.one", null, config.typeSliders.map(d => uses === "own" ? slider(`t_${at}.${d.id}`, d) : fixed(d, uses === "shared" ? 1 : d.id === "climb" ? null : 0))))),
        ]
    },

    ground: () => sets("ground", config.surfaces, config.surfaceSliders, "How each kind of ground behaves dry. The number beside each is its grip.", () => state?.surface),
    tyres: () => sets("tyres", config.tyres, config.tyreSliders, "What the tyres fitted to a car change. They multiply what the ground does.", () => state?.fitted),
    dig: () => [h("p.soft", null, "How spinning wheels sink a car, and what gets it out again."), group("dig")],
    mud: () => [h("p.soft", null, "Mud on the tyres, water, and how drag builds up."), group("tyres")],

    weather() {
        live2.wet = h("b.num")
        live2.grade = h("b")
        live2.next = h("span.soft")
        live2.hour = h("div")
        live2.hold = h("div")
        live2.soaked = []
        const rows = config.surfaces.filter(s => s.soaked).map(s => {
            const id = s.id + ".rain", d = config.soakSlider, now = h("b"), dry = h("span.soft"), far = h("span.num")
            const input = h("input", { type: "range", "aria-label": `${s.label}: how far`, min: d.min, max: d.max, step: d.step, disabled: !may(id) })
            const row = h("tr", null, h("th", { scope: "row" }, s.label), h("td.soft", null, soakedLabel(s)), h("td", null, h("div.far", null, input, far)), h("td.num", null, dry, now))
            const show = () => {
                const x = value(id), g = value(s.id + ".grip"), to = s.soaked.to ? value(s.soaked.to + ".grip") : s.soaked.grip
                input.value = x
                far.textContent = percent(x)
                row.classList.toggle("changed", x !== live[id])
                dry.textContent = `${g.toFixed(2)} to `
                now.textContent = (g + (to - g) * x * wetness()).toFixed(2)
            }
            input.addEventListener("input", () => { change({ [id]: Number(input.value) }); show() })
            live2.soaked.push(show)
            return row
        })
        const rain = h("input", { type: "checkbox", checked: value("rain") === 1, disabled: !may("rain"), onchange: e => { change({ rain: e.target.checked ? 1 : 0 }); drawGround() } })
        const out = h("div.weather", null,
            h("div.stack", null, h("div.now", null, live2.wet, h("p", null, live2.grade, h("br"), live2.next)), live2.hour, live2.hold,
                h("label.check.wide", null, h("span.grow", null, h("b", null, "Rain changes the ground"), h("br"), h("span.soft", null, "Off: the ground is always dry.")), rain),
                h("div.one", null, config.rainSliders.map(d => slider(d.id, d))),
                h("p.soft.small", null, admin ? "The server runs this clock, so these three count once pushed." : "The server runs this clock for everyone.")),
            h("div", null, h("h2", null, "What rain does to each ground"), h("p.soft", null, "At 100%, soaked ground behaves fully like the one beside it."),
                h("table", null, h("thead", null, h("tr", null, [["Ground", 27], ["Soaked, like", 22], ["How far", 31], ["Grip now", 20]].map(([t, w]) => h("th", { scope: "col", width: w + "%" }, t)))), h("tbody", null, rows))))
        drawGround()
        return out
    },
}

const group = id => h("div.two", { style: "margin-top: 16px" }, config.sliders.filter(d => d.group === id).map(d => slider(d.id, d)))
const soakedLabel = s => s.soaked.label ?? config.surfaces.find(x => x.id === s.soaked.to).label

function sets(name, all, sliders, intro, now) {
    const at = chosen[name] ??= all.some(s => s.id === now()) ? now() : all[0].id, one = all.find(s => s.id === at)
    const tags = {}
    const tag = s => {
        const other = sliders.some(d => value(`${s.id}.${d.id}`) !== live[`${s.id}.${d.id}`])
        tags[s.id].className = `tag num${other ? " own" : ""}`
        tags[s.id].textContent = name === "ground" ? plain(value(s.id + ".grip")) : other ? "Changed" : ""
    }
    const buttons = all.map(s => {
        const b = pick("", s.id === at, () => { chosen[name] = s.id; drawPage() })
        b.classList.toggle("here", s.id === now())
        b.append(s.label, tags[s.id] = h("span"))
        tag(s)
        return b
    })
    return [h("p.soft", null, intro), h("div.beside", null, h("div.list", null, buttons),
        h("div.detail", null, h("div.head", null, h("h2", null, one.label)),
            h("p.soft", null, at === "liquidmud" ? "What other mud turns into under enough water." : at === now() ? "You're on it now." : ""),
            h("div.one", null, sliders.map(d => slider(`${at}.${d.id}`, d, () => tag(one))), one.soaked && slider(at + ".rain", config.soakSlider))))]
}

// Types made here: a name, and vehicles from anywhere.
function make(t) {
    chosen.vehicles = t.id
    search = ""; adding = true; sure = false
    const taken = allTypes().map(typeName)
    let name = "New type"
    for (let i = 2; taken.includes(name); i++) name = `New type ${i}`
    change({ ["name." + t.id]: name, ["type." + t.id]: "shared", ...Object.fromEntries(config.typeSliders.map(d => [`t_${t.id}.${d.id}`, 1])) }, true)
    $("type-name").select()
}
function unmake(t) {
    const ids = ["type." + t.id, ...config.typeSliders.map(d => `t_${t.id}.${d.id}`)]
    if (clip?.from === t.id) clip = null
    adding = sure = false
    change({ ...Object.fromEntries(ids.map(id => [id, live[id]])), ["name." + t.id]: "", addons: value("addons").split(",").filter(p => p && !p.endsWith("=" + t.id)).join(",") }, true)
}
// Redrawing the page while its name is typed would take the focus.
function named(t, locked) {
    if (locked) return h("h2", null, typeName(t))
    return h("input.fld.name", { type: "text", id: "type-name", "aria-label": "Name of this type", maxLength: 24, value: typeName(t),
        oninput: e => {
            const name = e.target.value.trim()
            if (!name) return
            change({ ["name." + t.id]: name })
            document.querySelector(".list [aria-pressed=true] .called").textContent = name
        },
        onblur: e => { e.target.value = typeName(t) } })
}

// Vehicles put in this type: any in one made here, else those without a type.
function addons(type, added, locked) {
    const put = (model, to) => {
        const next = { ...added }
        if (to) next[model] = to
        else delete next[model]
        change({ addons: Object.entries(next).map(p => p.join("=")).sort().join(",") }, true)
    }
    const mine = names.filter(n => added[n.model] === type.id)
    const free = names.filter(n => !added[n.model] && (!n.type || type.custom && !config.never[n.type] && n.type !== "motorcycle"))
    const called = n => names.some(x => x !== n && x.label === n.label) ? `${n.label} (${n.model})` : n.label
    const chip = (n, title, go, mark) => h("button.sec", { type: "button", disabled: locked, title, "aria-label": `${title}: ${called(n)}`, onclick: go }, called(n), h("span.soft", null, mark))
    const found = h("div.chips")
    const fill = () => {
        const words = search.trim().toLowerCase(), hits = (words ? free : free.filter(n => !n.type)).filter(n => `${n.label} ${n.brand ?? ""} ${n.model}`.toLowerCase().includes(words))
        found.replaceChildren(...hits.map(n => chip(n, `Add to ${typeName(type)}`, () => put(n.model, type.id), " +")),
            ...(hits.length ? [] : [h("p.soft", null, words ? "No vehicle by that name to add." : "Every vehicle from No type is in a type now.")]))
    }
    fill()
    if (locked && !mine.length) return null
    return h("div.addons", null, h("h3", null, type.custom ? "Vehicles" : "Add-on vehicles"),
        h("div.chips", null, mine.map(n => chip(n, `Take out of ${typeName(type)}`, () => put(n.model), " \u00d7")),
            !locked && h("button.sec.hot", { type: "button", "aria-expanded": String(adding), onclick: () => { adding = !adding; search = ""; drawPage() } }, adding ? "Done" : type.custom ? "Add vehicles" : "Add from No type")),
        !locked && adding && h("div.finder", null,
            h("input.fld", { type: "text", placeholder: type.custom ? "Find any vehicle (No type is listed below)" : "Find a vehicle", "aria-label": "Find a vehicle to add", value: search, oninput: e => { search = e.target.value; fill() } }), found))
}

function drawPage() {
    if (!config || !focused) return
    if (page === "server" && !admin) page = "vehicles"
    if (page === "debug") return
    const at = $("page").scrollTop, same = $("page").dataset.page === page
    for (const k of Object.keys(live2)) delete live2[k]
    $("page").dataset.page = page
    $("page").replaceChildren(...[draws[page]()].flat())
    $("page").scrollTop = same ? at : 0
}

// What stays around the page, and which parts are up.
function drawFrame() {
    if (!config) return
    const n = changes().length, own = look?.list?.filter(p => p.own > 0).length ?? 0, inDebug = focused && page === "debug"
    const reset = admin && n === 0 && live.rule === "own" && own > 0
    $("window").hidden = !focused || inDebug
    $("debug").hidden = !(debug && !focused) && !inDebug
    $("bar").hidden = !inDebug
    $("why").hidden = !full
    $("less").textContent = full ? "Show less" : "Show all"
    $("free").hidden = !admin
    $("keep-debug").checked = debug
    $("badge").textContent = admin ? "Admin" : "Player"
    $("who").textContent = admin ? "You're editing the server's values. Only admins can push." : canEdit() ? "You can set your own values. Nobody else feels them." : "This server sets the values. You can look, not change them."
    // Rebuilt only on a change: a click must not lose its button under it.
    const sign = JSON.stringify([page, admin, changes()])
    if (sign !== navSign) document.querySelector("nav").replaceChildren(...Object.entries(PAGES).filter(([id]) => admin || id !== "server").map(([id, label]) => {
        const count = changes().filter(x => pageOf(x) === id).length
        return h("button", { type: "button", ...(id === page ? { "aria-current": "page" } : {}), onclick: () => go(id) }, label, h("span.small", null, count ? String(count) : ""))
    }))
    navSign = sign
    $("foot").textContent = admin ? n ? `${n} change${n === 1 ? "" : "s"}.` : "All pushed." : !canEdit() ? "View only." : n ? `${n} value${n === 1 ? " differs" : "s differ"} from the server's.` : "Same as the server's."
    $("foot-more").textContent = admin ? n ? "Only you feel them until you push." : reset ? `${own} player${own === 1 ? " has" : "s have"} changed their own values.` : `This is push ${v}.` : !canEdit() ? "An admin has set these for everyone." : "Saved on this PC."
    $("drop").hidden = !canEdit() || n === 0
    $("drop").textContent = admin ? "Discard" : "Use server values"
    $("push").hidden = !admin || !(n || reset)
    $("push").textContent = reset ? "Replace theirs" : "Push to everyone"
}

function go(id) {
    page = id
    chosen = {}
    drawPage()
    drawFrame()
    drawDebug()
    if (focused && (id === "server" || id === "weather")) send("look")
}

// The parts that change by themselves -----------------------------------------

function drawLook() {
    if (!live2.players || !look) return
    live2.players.replaceChildren(...(look.list ?? []).map(p => {
        const own = live.rule === "own" && p.own > 0
        return h("tr", null, h("th", { scope: "row" }, p.name), h(own ? "td.hot" : "td", null, own ? `${p.own} value${p.own === 1 ? "" : "s"} of their own` : "Server values"), h("td.num", null, p.v < v ? `${p.v}, waiting` : String(p.v)))
    }))
    const day = new Date().toDateString()
    live2.past.replaceChildren(...(look.past?.length ? look.past.map((e, i) => {
        const at = new Date(e.at * 1000), time = at.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
        const what = e.n ? titleOf(e.first) + (e.n > 1 ? ` and ${e.n - 1} more` : "") : "Players' own values replaced"
        return h("div.line", null, h("b.num", { style: "width: 34px" }, String(e.v)),
            h("span.grow", null, what, h("br"), h("span.soft.small", null, `${e.by}, ${at.toDateString() === day ? "today" : at.toLocaleDateString()} ${time}`)),
            i === 0 ? h("b", null, "Live") : h("button.tiny", { type: "button", onclick: () => send("load", { v: e.v }) }, "Load"))
    }) : [h("p.soft", null, "None yet. These are the mod's own values.")]))
}

const wetness = () => value("rain") === 1 ? ground.wet : 0
const GRADES = [[0.1, "Dry"], [0.4, "Damp"], [0.75, "Wet"], [2, "Soaked"]]
const grade = x => GRADES.find(([to]) => x < to)[1]

function drawGround() {
    if (!live2.wet) return
    const wet = wetness(), rains = ground.rain > live.rainFrom
    live2.wet.textContent = percent(wet)
    live2.grade.textContent = `${grade(wet)} ground`
    const minutes = x => `${Math.max(1, Math.round(x))} min`
    live2.next.textContent = value("rain") !== 1 ? "Rain is ignored."
        : ground.held ? `Held by an admin. By the rain it would be ${percent(ground.byRain)}.`
        : !ground.games ? "No game has said yet whether it rains."
        : rains ? wet > 0.99 ? "Raining." : `Raining. Soaked in ${minutes((1 - wet) * live.soakMin / ground.rain)}.`
        : wet > 0.01 ? `${ground.rain > 0 ? "Rain too light to count" : "No rain"}. Dry in ${minutes(wet * live.dryMin)}.` : ground.rain > 0 ? "Rain too light to count." : "No rain."
    for (const show of live2.soaked) show()

    // The last hour, a point a minute; younger servers have less.
    const points = [...(look?.hour ?? []), [ground.rain, wet]], x = i => 370 - (points.length - 1 - i) * 370 / 60, y = p => 108 - 100 * p
    const path = (k, from) => points.map((p, i) => `${i ? "L" : from}${x(i).toFixed(1)} ${y(p[k]).toFixed(1)}`).join(" ")
    const wettest = points.findIndex(p => p[0] > 0)
    live2.hour.replaceChildren(draw("svg", { viewBox: "0 0 450 130", role: "img", "aria-label": "Rain and ground wetness over the last hour" },
        draw("path", { d: "M0 8H370M0 58H370M0 108H370", stroke: "#4d4168" }),
        draw("path", { d: `M${x(0).toFixed(1)} 108 ${path(0, "L")} L370 108Z`, fill: "#a5d8ef", "fill-opacity": 0.28 }),
        draw("path", { d: path(1, "M"), fill: "none", stroke: "#a5d8ef", "stroke-width": 3 }),
        draw("text", { x: 378, y: Math.min(104, y(wet) + 5), style: "fill: #a5d8ef; font-weight: 600" }, "Wetness"),
        draw("text", { x: 0, y: 125, "fill-opacity": 0.76 }, "1 hour ago"), draw("text", { x: 378, y: 125, "fill-opacity": 0.76 }, "Now"),
        ...(wettest >= 0 ? [draw("text", { x: Math.min(355, Math.max(110, (x(wettest) + 370) / 2)), y: 125, "text-anchor": "middle", "fill-opacity": 0.76 }, "Rain")] : [])))

    live2.hold.hidden = !admin
    // Rebuilt only on a change: a click must not lose its button under it.
    const now = ground.held ? ground.wet : -1
    if (live2.held !== now) {
        live2.held = now
        live2.hold.replaceChildren(h("p", { style: "margin-bottom: 6px" }, "Ground wetness for everyone"),
            h("div.seg", null, [["Follow rain", -1], ["Dry", 0], ["Wet", 0.6], ["Soaked", 1]].map(([label, level]) => pick(label, now === level, () => send("hold", { level })))))
    }
}

// Debug -----------------------------------------------------------------------

const trace = [] // { at, depth, spin }
const SPAN = 20000
const TYRES = { on: "On this car only", gone: "This car has no wheels to give it to", none: "This client can't change grip" }

function drawDebug() {
    if ($("debug").hidden || !config) return
    const s = state
    if (!s?.car) {
        const type = typeName(config.types.find(t => t.id === s?.kind))
        $("what").replaceChildren(h("h1", null, s?.vehicle ?? "Bogging"),
            h("p.soft", { style: "margin-top: 6px" }, s?.error ? "Script error: " + s.error : s?.stock ? `${type} are set to Stock, so the mod leaves this alone.` : s?.other ? "The mod can't bog this kind of vehicle." : "Drive a car to see what the ground does to it."))
        $("why").replaceChildren()
        $("why").hidden = true
        return
    }
    $("why").hidden = !full
    const w = s.why ?? {}, g = s.ground ?? {}, wet = wetness()
    const n = (x, d = 2) => typeof x === "number" ? x.toFixed(d) : "-"
    const rate = x => typeof x === "number" ? `${x >= 0 ? "+" : ""}${(x * 100).toFixed(1)} %/s` : "-"
    const doing = s.stuck ? "Stuck: it needs a tow or a winch" : s.air ? "In the air" : s.rock > 0 && w.climb < 0 ? "Rocking free" : w.dig > 0 ? "Digging in" : s.water ? "In water" : "Rolling"
    const surface = config.surfaces.find(x => x.id === s.surface)
    const meter = (label, part, text, color) => h("div.meter", null, h("span", null, label), h("i", null, h("span", { style: `width: ${Math.max(0, Math.min(1, part)) * 100}%; background: ${color}` })), h("b.num", null, text))
    const wheel = i => h("span", null, h("b", null, s.names[i].replace(/, .*/, "")), h("br"), h("span.soft.small", null, s.names[i].match(/, (.*)/)?.[1] ?? "no water"),
        s.wheels?.[i] && [h("br"), h("span.small.num", null, `Grip ${percent(s.wheels[i].grip)}, dug in ${percent(s.wheels[i].depth)}`)])
    const tyre = (x, y) => draw("rect", { x, y, width: 14, height: 32, rx: 4, fill: "#e08a5c" })
    const now = trace.at(-1).at, path = k => trace.map((p, i) => `${i ? "L" : "M"}${(300 - (now - p.at) * 300 / SPAN).toFixed(1)} ${(108 - 96 * p[k]).toFixed(1)}`).join(" ")
    let dy = Math.max(44, 113 - 96 * s.depth)
    let sy = Math.max(44, 113 - 96 * s.spin)
    if (Math.abs(dy - sy) < 17) { // apart, the higher line's on top
        const top = Math.min(dy, sy, 95)
        ;[sy, dy] = s.spin > s.depth ? [top, top + 18] : [top + 18, top]
    }
    $("what").replaceChildren(
        h("div.both", null, h("h1", null, surface?.label ?? "No ground"), h("h2.num", null, `${Math.round(s.speed)} km/h`)),
        h("p.both", { style: "margin-top: 6px" }, h("b.hot", null, doing), h("b", { style: "color: var(--water)" }, wet > 0 ? `${ground.rain > live.rainFrom ? "Raining, ground" : "Ground"} ${percent(wet)} wet` : "")),
        meter("Dug in", s.depth, percent(s.depth), "var(--mud)"), meter("Wheelspin", s.spin, percent(s.spin), "var(--water)"), meter("Tyre mud", s.mud, percent(s.mud), "var(--mud)"),
        meter("Grip", s.grip, percent(s.grip), "#ffffff"), meter("Drag", s.drag / 12, n(s.drag, 1), "#ffffff"),
        h("h3", null, "Under each wheel"),
        h("div.wheels", null, h("div", null, wheel(0), wheel(2)),
            draw("svg", { viewBox: "0 0 76 136", role: "img", "aria-label": "Car seen from above, front at the top" }, tyre(2, 18), tyre(60, 18), tyre(2, 90), tyre(60, 90),
                draw("rect", { x: 14, y: 4, width: 48, height: 128, rx: 12, fill: "#a02e62" }), draw("path", { d: "M20 44Q38 34 56 44L53 60H23Z", fill: "#160c2e" }), draw("rect", { x: 21, y: 84, width: 34, height: 42, rx: 3, fill: "#6d1c42" })),
            h("div", null, wheel(1), wheel(3))),
        h("h3", null, "Last 20 seconds"),
        draw("svg", { viewBox: "0 0 390 116", role: "img", "aria-label": "Depth and wheelspin over the last 20 seconds" },
            draw("path", { d: "M0 12H300M0 60H300M0 108H300", stroke: "#4d4168" }),
            draw("path", { d: `M0 ${108 - 96 * value("stuckAt")}H300`, stroke: "#ffb15c", "stroke-width": 1.5, "stroke-dasharray": "4 4" }), draw("text", { x: 308, y: 113 - 96 * value("stuckAt"), style: "fill: #ffcf9e" }, "Stuck"),
            draw("path", { d: path("spin"), fill: "none", stroke: "#a5d8ef", "stroke-width": 2 }), draw("path", { d: path("depth"), fill: "none", stroke: "#e08a5c", "stroke-width": 3 }),
            draw("text", { x: 308, y: dy, style: "fill: #e08a5c; font-weight: 600" }, "Dug in"), draw("text", { x: 308, y: sy, style: "fill: #a5d8ef; font-weight: 600" }, "Wheelspin")))
    if (!full) return
    const sums = (...all) => h("div.sums.num", null, all.map(([label, x]) => h("div", null, h("b", null, x), label)))
    const rows = (title, ...all) => [h("h3", null, title), h("dl.num", null, all.flatMap(([k, x]) => [h("dt", null, k), h("dd", null, x)]))]
    const type = config.types.find(t => t.id === s.kind)
    $("why").replaceChildren(
        h("h3", { style: "margin-top: 0" }, "Grip"), sums(["Ground", n(g.grip)], ["× depth", n(w.timesDepth)], ["× tyre mud", n(w.timesMud)], ["Result", n(w.gripWant)]),
        h("h3", null, "Drag, m/s²"), sums(["Ground", n(g.drag)], ["+ hole", n(w.depthDrag)], ["Rocking", w.timesRock < 1 ? `−${percent(1 - w.timesRock)}` : "0%"], ["Result", n(w.dragWant)]),
        ...rows("Depth is changing by", ["Wheelspin", rate(w.dig)], ["Crawling", `${rate(w.crawl)}, settled ${percent(w.settled ?? 0)}`], ["Rolling out", rate(w.climb)],
            ["Deepest here", `${percent(g.sink ?? 0)}, stuck from ${percent(value("stuckAt"))}`]),
        ...rows("Driver and wheels", ["Gas, brake, used", `${n(s.gas)}, ${n(s.brake)}, ${n(s.throttle)}`], ["Wheels now, wanted", `${n(w.wheels, 1)}, ${n(w.wanted, 1)} m/s`], ["Car, wheels faster by", `${n(s.along, 1)}, ${n(w.slip, 1)} m/s`],
            ["Ground lets them spin", percent(w.loose ?? 0)], ["Tyres", config.tyres.find(t => t.id === s.fitted)?.label ?? "-"], ["Fitted", s.tyreName ?? "not known"], ["Tyre mud", `${rate(w.mudRate)}, up to ${percent(g.mud ?? 0)}`]),
        ...rows("Water and weather", ["Over the wheels", `${n(s.pool?.deep)} m, ${percent(s.pool?.liquid ?? 0)} liquid mud`], ["Water, ground height", s.pool?.by ? `${n(s.pool.height)}, ${n(s.pool.ground)} (${s.pool.by})` : "no water found"],
            ["Rain now", `${n(ground.rain)}, from ${ground.games} game${ground.games === 1 ? "" : "s"}`], ["Ground wetness", `${percent(wet)}, ${ground.held ? "held by an admin" : "follows the rain"}`],
            ["Rain has made it", surface?.soaked ? `${percent(s.pool?.soaked ?? 0)} like ${soakedLabel(surface).toLowerCase()}` : "no different"]),
        ...rows("Sent to the game", ["Grip", `${[0, 1, 2, 3].map(i => s.wheels?.[i] ? n(s.wheels[i].grip) : "-").join(", ")}`], ["It counts", TYRES[s.tyres] ?? s.tyres], ["Slowing the car", `${n(s.slowing)} m/s²`], ["Frame", `${n(s.frame, 1)} ms`]),
        ...rows("Where the values come from", ["Vehicle", `${s.vehicle}, ${typeName(type) ?? "-"}`], ["This type uses", s.uses === "own" ? "Its own values" : "Shared values"],
            ["Values", changes().length ? `Push ${v} and ${changes().length} of ${admin ? "your draft" : "your own"}` : v ? `Server, push ${v}` : "The mod's own"]))
}

function read(s) {
    const before = state
    state = s
    const now = performance.now()
    if (s.car) trace.push({ at: now, depth: s.depth, spin: s.spin })
    else trace.length = 0
    while (trace.length && now - trace[0].at > SPAN) trace.shift()
    drawDebug()
    // The list marks what the car is on, but never under a slider being dragged.
    if (focused && page !== "debug" && (before?.surface !== s.surface || before?.kind !== s.kind || before?.fitted !== s.fitted)) {
        const now = page === "ground" ? s.surface : page === "tyres" ? s.fitted : page === "vehicles" ? s.kind : null
        const all = page === "ground" ? config?.surfaces : page === "tyres" ? config?.tyres : page === "vehicles" ? config?.types : null
        if (all) document.querySelectorAll(".list button").forEach((b, i) => b.classList.toggle("here", all[i].id === now))
    }
}

// Asking, telling, the keys ---------------------------------------------------

let quiet = 0
function tell(text, bad) {
    $("toast").textContent = text
    $("toast").classList.toggle("bad", !!bad)
    $("toast").hidden = !focused && !debug
    clearTimeout(quiet)
    quiet = setTimeout(() => { $("toast").hidden = true }, 6000)
}

function ask() {
    const ids = changes(), own = value("rule") === "own"
    $("ask-title").textContent = ids.length ? `Push ${ids.length} change${ids.length === 1 ? "" : "s"} to everyone?` : "Replace players' own values?"
    $("ask-list").replaceChildren(...ids.map(id => difference(id)))
    $("ask-replace").hidden = !own || !ids.length
    $("replace").checked = false
    $("ask").hidden = false
    $("confirm").focus()
    askedFor = !ids.length
}
$("push").addEventListener("click", ask)
$("cancel").addEventListener("click", () => { $("ask").hidden = true })
$("confirm").addEventListener("click", () => {
    $("ask").hidden = true
    send("push", { replace: askedFor || $("replace").checked })
})
$("drop").addEventListener("click", () => send("drop"))
$("keep-debug").addEventListener("change", e => send("debug", { on: e.target.checked }))
$("less").addEventListener("click", () => { full = !full; drawFrame(); drawDebug() })
$("mark").addEventListener("click", () => send("mark"))
$("free").addEventListener("click", () => send("free"))
$("settings").addEventListener("click", () => go(admin ? "server" : "vehicles"))
const leave = () => { $("ask").hidden = true; send("leave") }
$("drive").addEventListener("click", leave)
// From the debug page, it stays up: that is what it was opened for.
$("drive2").addEventListener("click", () => { send("debug", { on: true }); leave() })

// Only a press that began here: the F4 that opened the window ends in the page.
let pressed = null
document.addEventListener("keydown", e => { if (!e.repeat) pressed = e.key })
document.addEventListener("keyup", e => {
    if (e.key === pressed && (e.key === "Escape" || e.key === "F4")) {
        if (e.key === "Escape" && !$("ask").hidden) $("ask").hidden = true
        else leave()
    }
    pressed = null
})
setInterval(() => { if (focused && (page === "server" || page === "weather")) send("look") }, 2000)

let keptFor = null
ugc.onMessage(m => {
    if (m.config) {
        config = m.config
        const add = (id, d, title) => { limits[id] = d; titles[id] = typeof title === "function" ? title : () => title }
        const low = d => d.label.toLowerCase()
        for (const d of [...config.sliders, ...config.rainSliders]) add(d.id, d, d.label)
        for (const s of config.surfaces) {
            for (const d of config.surfaceSliders) add(`${s.id}.${d.id}`, d, `${s.label}: ${low(d)}`)
            add(s.id + ".rain", config.soakSlider, `${s.label}: change when soaked`)
        }
        for (const s of config.tyres) for (const d of config.tyreSliders) add(`${s.id}.${d.id}`, d, `${s.label} tyres: ${low(d)}`)
        for (const t of config.types) {
            titles["type." + t.id] = () => typeName(t)
            if (t.custom) titles["name." + t.id] = () => "Your own type"
            for (const d of config.typeSliders) add(`t_${t.id}.${d.id}`, d, () => `${typeName(t)}: ${low(d)}`)
        }
    }
    if (m.names) names = m.names.map(([model, label, brand, type]) => ({ model, label: label ?? model, brand, type }))
    if (m.live) {
        const was = admin
        live = m.live
        edits = { ...m.edits } // an empty Lua table comes as a list
        admin = m.admin
        v = m.v
        server = m.server ?? null
        if (server && keptFor !== server) {
            keptFor = server
            const mine = kept(server)
            send("kept", { server, edits: mine.edits, seen: mine.seen })
        } else keep()
        if (admin && !was) page = "server"
        drawPage()
        if (focused && page === "server") send("look")
    }
    if (m.focused !== undefined) {
        const opened = m.focused && !focused
        focused = m.focused
        debug = m.debug
        if (opened) {
            if (page === "debug") page = admin ? "server" : "vehicles"
            chosen = {}
            drawFrame()
            go(page)
        }
        if (!focused) $("ask").hidden = true
        if (!focused && !debug) $("toast").hidden = true
    }
    if (m.ground) { ground = m.ground; drawGround() }
    if (m.look) { look = m.look; drawLook(); drawGround() }
    if (m.told) tell(m.told, m.bad)
    if (m.state) read(m.state)
    if (m.live || m.focused !== undefined || m.look) drawFrame()
})
send("ready")
