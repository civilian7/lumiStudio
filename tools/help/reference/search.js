const $ = id => document.getElementById(id);
const tree = $("tree"), results = $("results"), query = $("query");
const current = location.pathname.split("/").pop().match(/^u-(.*)\.html$/)?.[1];
const narrow = matchMedia("(max-width: 760px)");
const storageKey = "reference:" + location.pathname.replace(/[^/]+$/, "");
let state = {};
try { state = JSON.parse(sessionStorage.getItem(storageKey)) || {}; } catch {}
const opened = new Set(state.open || []);
const nodes = new Map();

function element(tag, text) {
  const el = document.createElement(tag);
  el.textContent = text;
  return el;
}
function href(unit, anchor) {
  return "u-" + unit + ".html#" + anchor;
}
function branch(parent, id, title, children) {
  const box = document.createElement("details");
  const summary = document.createElement("summary");
  summary.append(title);
  box.append(summary);
  parent.append(box);
  let built = false;
  function expand() {
    if (!built) {
      built = true;
      children(box);
    }
    box.open = true;
    opened.add(id);
  }
  summary.addEventListener("click", e => {
    if (e.target.closest("a")) return;
    e.preventDefault();
    if (box.open) {
      box.open = false;
      opened.delete(id);
    } else expand();
  });
  nodes.set(id, expand);
  if (opened.has(id)) expand();
}
function link(unit, anchor, title) {
  const a = element("a", title);
  a.href = href(unit, anchor);
  return a;
}
function members(box, u, owner) {
  const map = units[u][2];
  const groups = new Map();
  for (const row of map[owner] || []) {
    if (!groups.has(row[2])) groups.set(row[2], []);
    groups.get(row[2]).push(row);
  }
  for (const [kind, rows] of groups) {
    branch(box, u + "#" + owner + ":" + kind, labels[kind] + " (" + rows.length + ")", group => {
      for (const [name, anchor] of rows) {
        const a = link(u, anchor, name);
        if (map[anchor]) branch(group, href(u, anchor), a, child => members(child, u, anchor));
        else group.append(a);
      }
    });
  }
}
function unitRow(parent, u) {
  const [name, ns] = units[u];
  const a = link(u, "top", name);
  a.title = name;
  branch(parent, href(u, "top"), a, box => members(box, u, ""));
}
function letter(u) {
  return units[u][0].split(".")[1]?.[0].toUpperCase() || "#";
}
for (const ns of namespaces) {
  const list = Object.keys(units).filter(u => units[u][1] === ns);
  branch(tree, ns, ns + " (" + list.length + ")", parent => {
    if (list.length <= 48) return list.forEach(u => unitRow(parent, u));
    for (const initial of new Set(list.map(letter))) {
      const group = list.filter(u => letter(u) === initial);
      branch(parent, ns + "/" + initial, initial + " (" + group.length + ")", box =>
        group.forEach(u => unitRow(box, u)));
    }
  });
}
function selectCurrent() {
  if (!units[current]) return;
  const [, ns, map] = units[current];
  nodes.get(ns)();
  nodes.get(ns + "/" + letter(current))?.();
  nodes.get(href(current, "top"))?.();
  const target = location.hash.slice(1).split(":")[0];
  let owner = "";
  let selected = "top";
  while (target && map[owner]) {
    const row = map[owner].find(([, id]) => target === id || target.startsWith(id + "."));
    if (!row) break;
    nodes.get(current + "#" + owner + ":" + row[2])?.();
    selected = row[1];
    nodes.get(href(current, selected))?.();
    if (target === selected) break;
    owner = selected;
  }
  tree.querySelector("[aria-current]")?.removeAttribute("aria-current");
  const a = tree.querySelector('a[href="' + href(current, selected) + '"]');
  if (a) {
    a.setAttribute("aria-current", "page");
    const rect = a.getBoundingClientRect(), panel = tree.getBoundingClientRect();
    if (rect.top < panel.top || rect.bottom > panel.bottom)
      tree.scrollTop += rect.top - panel.top - panel.height / 3;
  }
}
function save() {
  try { sessionStorage.setItem(storageKey, JSON.stringify({open: [...opened], scroll: tree.scrollTop})); } catch {}
}
function sidebar(show) {
  document.body.classList.toggle("closed", !show);
  $("toggle").setAttribute("aria-expanded", String(show));
  if (show && !query.value) selectCurrent();
}
sidebar(!narrow.matches);
$("toggle").onclick = () => sidebar(document.body.classList.contains("closed"));
narrow.onchange = () => sidebar(!narrow.matches);
tree.scrollTop = state.scroll || 0;
selectCurrent();
addEventListener("pagehide", save);
addEventListener("hashchange", selectCurrent);

let timer;
function search() {
  clearTimeout(timer);
  const text = query.value.trim().toLowerCase();
  results.replaceChildren();
  tree.hidden = !!text;
  results.hidden = !text;
  if (!text) return;
  const buckets = [[], [], [], [], []];
  let total = 0;
  function add(u, anchor, name, path, kind) {
    const short = name.toLowerCase(), full = path.toLowerCase();
    const score = full === text || (short === text && !anchor.includes(".")) ? 0 :
      full.endsWith("." + text) ? 1 : short.startsWith(text) ? 2 :
      short.includes(text) ? 3 : full.includes(text) ? 4 : -1;
    if (score < 0) return;
    total++;
    if (buckets[score].length >= 100) return;
    buckets[score].push([u, anchor, name, path, kind]);
  }
  const split = text.lastIndexOf(".");
  const qualifier = text.slice(0, split);
  for (const [u, [unit, , map, bases]] of Object.entries(units)) {
    add(u, "top", unit, unit, "유닛");
    const walk = (owner, path) => {
      for (const [name, anchor, kind] of map[owner] || []) {
        const full = path + "." + name;
        add(u, anchor, name, full, labels[kind]);
        if (split > 0 && bases[anchor] && (name.toLowerCase() === qualifier ||
            full.toLowerCase() === qualifier)) {
          const seen = new Set((map[anchor] || []).map(row => row[0].toLowerCase()));
          const visited = new Set();
          let base = bases[anchor];
          while (base && !visited.has(base)) {
            visited.add(base);
            const [parent, id, declaredBy] = base;
            for (const [member, target, type] of units[parent][2][id] || []) {
              if (seen.has(member.toLowerCase())) continue;
              seen.add(member.toLowerCase());
              add(parent, target, member, full + "." + member, labels[type] + " · " + declaredBy);
            }
            base = units[parent][3][id];
          }
        }
        if (map[anchor]) walk(anchor, full);
      }
    };
    walk("", unit);
  }
  results.append(element("small", total ? "검색 결과 " + total + "건" + (total > 100 ? " · 상위 100건" : "") : "검색 결과가 없습니다."));
  for (const [u, anchor, name, path, kind] of buckets.flat().slice(0, 100)) {
    const a = link(u, anchor, name);
    a.append(element("small", kind + " · " + path));
    results.append(a);
  }
  results.scrollTop = 0;
}
query.oninput = () => { clearTimeout(timer); timer = setTimeout(search, 160); };
query.onkeydown = e => {
  if (e.isComposing) return;
  if (e.key === "Enter") { search(); results.querySelector("a")?.click(); }
  if (e.key === "Escape") { query.value = ""; search(); }
};
$("sidebar").addEventListener("click", e => {
  const a = e.target.closest("a");
  if (!a || e.ctrlKey || e.metaKey || e.shiftKey) return;
  if (query.value) {
    query.value = "";
    search();
    setTimeout(selectCurrent, 0);
  }
  if (narrow.matches) sidebar(false);
  save();
});
addEventListener("keydown", e => {
  if (e.key === "/" && document.activeElement !== query) {
    e.preventDefault();
    sidebar(true);
    query.focus();
  }
});


const pageTitle = document.querySelector("main h1");
const unitPage = $("unit-page");
let activePage = unitPage;
function listings(id) {
  const groups = new Map(), visited = new Set(), seen = new Set();
  let u = current, owner = id;
  while (owner && !visited.has(href(u, owner))) {
    visited.add(href(u, owner));
    for (const [name, anchor, kind, access, description] of units[u][2][owner] || []) {
      const key = kind + ":" + name.toLowerCase();
      if (seen.has(key)) continue;
      seen.add(key);
      if (!groups.has(kind)) groups.set(kind, []);
      groups.get(kind).push({name, u, anchor, access, description, inherited: owner !== id || u !== current});
    }
    const base = units[u][3][owner];
    if (!base) break;
    [u, owner] = base;
  }
  return groups;
}
function memberList(article, id, kind, rows) {
  const section = element("section", "");
  section.id = "listing";
  section.append(link(current, id, "↑ " + article.dataset.title));
  const form = element("div", "");
  form.className = "filters";
  function checkbox(text) {
    const label = element("label", text);
    const check = document.createElement("input");
    check.type = "checkbox";
    check.checked = true;
    label.prepend(check);
    form.append(label);
    return check;
  }
  const inherited = checkbox("상속 멤버"), protectedBox = checkbox("protected");
  const table = document.createElement("table");
  const head = table.createTHead().insertRow();
  for (const label of ["이름", "접근 수준", "설명"]) head.append(element("th", label));
  const body = table.createTBody();
  for (const item of rows.sort((a,b) => a.name.localeCompare(b.name))) {
    const tr = body.insertRow();
    const name = tr.insertCell();
    name.append(link(item.u, item.anchor, item.name));
    if (item.inherited) {
      tr.classList.add("inherited");
      name.append(element("small", "상속"));
    }
    if (item.access.includes("protected")) tr.classList.add("protected");
    tr.insertCell().textContent = item.access || "—";
    tr.insertCell().textContent = item.description;
  }
  const empty = element("p", "표시할 멤버가 없습니다.");
  function filter() {
    for (const tr of body.rows) {
      tr.hidden = (!inherited.checked && tr.classList.contains("inherited")) ||
        (!protectedBox.checked && tr.classList.contains("protected"));
    }
    empty.hidden = !!body.querySelector("tr:not([hidden])");
  }
  form.onchange = filter;
  filter();
  section.append(form, table, empty);
  pageTitle.after(section);
}
function showTopic() {
  if (!unitPage) return;
  $("listing")?.remove();
  $("categories")?.remove();
  activePage.hidden = true;
  const [id, category] = location.hash.slice(1).split(":");
  const target = $(id);
  activePage = target?.matches("article[data-title]") ? target : unitPage;
  const groups = activePage === unitPage ? new Map() : listings(id);
  const title = activePage.dataset.title || units[current][0];
  pageTitle.textContent = title;
  if (groups.has(category)) {
    pageTitle.textContent += " " + labels[category];
    memberList(activePage, id, category, groups.get(category));
  } else {
    activePage.hidden = false;
    for (const table of activePage.querySelectorAll(".meta")) {
      const headers = table.querySelectorAll("th");
      table.querySelectorAll("td").forEach((td, i) => td.dataset.label = headers[i].textContent);
    }
    if (groups.size) {
      const bar = element("nav", "");
      bar.id = "categories";
      for (const k of new Set(["method","property","event","field",...groups.keys()])) {
        if (groups.has(k)) bar.append(link(current, id + ":" + k, labels[k]));
      }
      activePage.querySelector("nav").after(bar);
    }
  }
  document.title = pageTitle.textContent + " – RTL/VCL";
  window.scrollTo(0, 0);
}
addEventListener("hashchange", showTopic);
showTopic();
const topLink = document.querySelector("header a:last-child");
topLink.onclick = e => { e.preventDefault(); window.scrollTo(0, 0); };
