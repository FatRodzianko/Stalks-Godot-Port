// The remote news editor's script. See index.html for what the page is.
"use strict";

// ------------------------------------------------------------ setup

const API = "https://api.github.com";
const WORKFLOW = "news-inbox.yml";
const DATA_BRANCH = "news-data";
const MOVES = ["Crash", "Down", "Flat", "Up", "Surge"];
const OUTCOMES = ["Falls sharply", "Falls", "Holds", "Rises", "Rises sharply"];
const STATE_LABELS = { done: "✓", generic: "generic", placeholder: "place\u00adholder", missing: "missing", not_needed: "—" };
const FIELD_LABELS = { headline: "Headline", text: "Text", amount: "Effect amount", plays_once: "Plays once a match" };
const POLL_MS = 5000;
// A batch is one workflow input, which GitHub caps at 65,535 characters.
// Lines past this go in the next batch.
const MAX_BATCH_CHARS = 60000;
// The same cap as tools/news_inbox/check_batch.sh.
const MAX_BATCH_LINES = 60;

// The repository: <owner>.github.io/<repo>/ on Pages. ?repo=owner/name
// overrides it, but only on a copy run on this computer, for trying the page:
// on the live page a link could otherwise point it at someone else's data
// (D358).
function repoFromLocation() {
  const local = location.protocol === "file:" || ["localhost", "127.0.0.1"].includes(location.hostname);
  const given = new URLSearchParams(location.search).get("repo");
  if (local && given && /^[\w.-]+\/[\w.-]+$/.test(given)) return given;
  const owner = location.hostname.split(".")[0];
  const name = location.pathname.split("/").filter(Boolean)[0] || "";
  return owner && name ? `${owner}/${name}` : "";
}
const REPO = repoFromLocation();

// The token is kept in sessionStorage: this tab only, gone when it closes.
// Only if the owner ticks "Remember on this device" does it go in
// localStorage. Browser storage belongs to the whole origin,
// <owner>.github.io, which every GitHub Pages site of the same account shares,
// so any of them could read a remembered token (decisions.md D358).
//
// Everything else kept on this device, in localStorage:
// - draft.<key>: a form being written, saved on every keystroke;
// - ready: lines saved and waiting for Send all, [{key, label, request, message}];
// - batches: batches sent, newest first, each with its lines, so a line that
//   was not committed goes back to ready.
const store = {
  get token() { return sessionStorage.getItem("news.token") || localStorage.getItem("news.token") || ""; },
  saveToken(value, remember) {
    sessionStorage.setItem("news.token", value);
    if (remember) localStorage.setItem("news.token", value); else localStorage.removeItem("news.token");
  },
  forgetToken() { sessionStorage.removeItem("news.token"); localStorage.removeItem("news.token"); },
  get ready() { return JSON.parse(localStorage.getItem("news.ready") || "[]"); },
  set ready(list) { localStorage.setItem("news.ready", JSON.stringify(list)); },
  get batches() { return JSON.parse(localStorage.getItem("news.batches") || "[]"); },
  set batches(list) { localStorage.setItem("news.batches", JSON.stringify(list.slice(0, 30))); },
  draft(key) { return JSON.parse(localStorage.getItem("news.draft." + key) || "null"); },
  setDraft(key, value) { localStorage.setItem("news.draft." + key, JSON.stringify(value)); },
  clearDraft(key) { localStorage.removeItem("news.draft." + key); },
};

let DATA = null;
let view = { tab: "coverage", mode: "company", subject: "", pendingOnly: true, kindsOpen: false, companiesOpen: false, descriptionOpen: true, companySort: null, strategy: "", chatPendingOnly: true, chatRulesOpen: false };

// Makes an element. Text is always set as text, never parsed as HTML.
function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue;
    if (key === "class") node.className = value;
    else if (key === "text") node.textContent = value;
    // Through the style object, which the Content-Security-Policy allows; a
    // style attribute it would block.
    else if (key === "style") node.style.cssText = value;
    // A link goes only to GitHub, whatever the data says.
    else if (key === "href" && !String(value).startsWith("https://github.com/")) continue;
    else if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else node.setAttribute(key, value === true ? "" : value);
  }
  for (const child of children.flat()) {
    if (child === null || child === undefined || child === false) continue;
    node.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return node;
}
const $ = (id) => document.getElementById(id);

// Replaces a node's children, skipping empty ones and flattening lists, as
// el() does for a new node.
function fill(node, ...children) {
  node.replaceChildren(...children.flat(Infinity).filter((child) => child !== null && child !== undefined && child !== false));
}

// ------------------------------------------------------------ GitHub

async function gh(path, options = {}) {
  return fetch(API + path, {
    cache: "no-store",
    ...options,
    headers: {
      "Accept": options.raw ? "application/vnd.github.raw+json" : "application/vnd.github+json",
      "Authorization": "Bearer " + store.token,
      "X-GitHub-Api-Version": "2022-11-28",
      ...(options.body ? { "Content-Type": "application/json" } : {}),
    },
  });
}

async function readDataFile(path) {
  const response = await gh(`/repos/${REPO}/contents/${path}?ref=${DATA_BRANCH}`, { raw: true });
  if (response.status === 404) return null;
  if (response.status === 403) throw new Error("This token cannot read the page data. It needs Contents: Read-only.");
  if (!response.ok) throw new Error(`GitHub answered ${response.status} for ${path}.`);
  return response.json();
}

// Refused unless the token's account can write to this repository and the
// token may read its workflow runs. A convenience: GitHub itself refuses a
// batch from anyone without write access.
async function checkToken() {
  const user = await gh("/user");
  if (!user.ok) return "GitHub did not accept this token.";
  const repo = await gh(`/repos/${REPO}`);
  if (!repo.ok) return `This token cannot see ${REPO}.`;
  const info = await repo.json();
  if (!info.permissions || !info.permissions.push) return "This token cannot save news to this repository.";
  const runs = await gh(`/repos/${REPO}/actions/workflows/${WORKFLOW}/runs?per_page=1`);
  if (!runs.ok) return "This token is missing the Actions permission (Read and write).";
  return "";
}

async function loadData() {
  const data = await readDataFile("coverage.json");
  if (!data) throw new Error("No page data yet. It appears after the News inbox workflow first runs: push to main, or run it once from the Actions tab.");
  DATA = data;
  if (!view.subject) view.subject = DATA.companies[0].id;
}

// ------------------------------------------------------------ sign in

function showSignIn(message = "") {
  $("navbar").hidden = true;
  $("refreshBtn").hidden = true;
  fill($("side"));
  const input = el("input", { type: "password", id: "tokenInput", autocomplete: "off", placeholder: "github_pat_…" });
  const remember = el("input", { type: "checkbox", id: "rememberInput" });
  fill($("main"), 
    el("div", { class: "card" },
      el("h2", { text: "Sign in with a GitHub access token" }),
      el("div", { class: "sub", text: `A fine-grained token for ${REPO || "this repository"} with Actions: Read and write and Contents: Read-only, and nothing else. docs/development.md, "Writing news from a phone", says how to make one.` })),
    el("div", { class: "field" },
      el("label", { for: "tokenInput", text: "Access token" }), input,
      el("div", { class: "tag", text: "Sent only to api.github.com. Kept until this tab is closed." })),
    el("label", { class: "sub" }, remember, " Remember on this device"),
    el("div", { class: "tag", text: "Only if you have no other GitHub Pages site on this account: every one of them shares this page's storage and could read a remembered token." }),
    el("button", { class: "btn primary", text: "Sign in", onclick: signIn }),
    message ? el("div", { class: "errors", text: message }) : null,
    REPO ? null : el("div", { class: "errors", text: "Cannot tell which repository this page is for. Open it from GitHub Pages, or add ?repo=owner/name to the address." }),
  );
}

async function signIn() {
  const token = $("tokenInput").value.trim();
  if (!token) return;
  store.saveToken(token, $("rememberInput").checked);
  $("main").append(el("div", { class: "sub", text: "Checking…" }));
  let problem = "";
  try { problem = await checkToken(); } catch (error) { problem = "Could not reach GitHub."; }
  if (problem) { store.forgetToken(); showSignIn(problem); return; }
  start();
}

// Signing out forgets the token only. Drafts and ready lines stay.
function signOut() {
  store.forgetToken();
  DATA = null;
  showSignIn();
}

// ------------------------------------------------------------ coverage

function entries() {
  if (view.mode === "company") return DATA.companies;
  if (view.mode === "industry") return DATA.industries;
  return [{ id: "", name: "Not tied to a company or industry", rows: DATA.global }];
}

// How many ready or sending lines are written for each cell, by
// "row|subject|cell".
// New lines ready or sending, counted by cell; and the ids of lines with an
// edit ready or sending, under `edits`, so their cells turn blue too.
function waitingByCell() {
  const counts = { edits: new Set() };
  const sending = store.batches.filter((batch) => batch.state === "sent").flatMap((batch) => batch.lines);
  for (const line of [...store.ready, ...sending]) {
    if (line.request.kind === "chat") continue;
    if (line.request.action === "edit") counts.edits.add(line.request.id);
    const slot = line.request.slot;
    if (!slot) continue;
    const key = `${slot.row}|${slot.subject}|${slot.cell}`;
    counts[key] = (counts[key] || 0) + 1;
  }
  return counts;
}

function showCoverage() {
  view.tab = "coverage";
  markNav();
  const list = entries();
  const entry = list.find((each) => each.id === view.subject) || list[0];
  view.subject = entry.id;
  const waiting = waitingByCell();
  const seg = el("div", { class: "seg" },
    ["company", "industry", "other"].map((mode) => el("button", {
      class: view.mode === mode ? "on" : "", text: mode[0].toUpperCase() + mode.slice(1),
      onclick: () => { view.mode = mode; view.subject = ""; showCoverage(); },
    })));
  const picker = view.mode === "other" ? null : el("select", {
    onchange: (event) => { view.subject = event.target.value; showCoverage(); },
  }, list.map((each) => el("option", { value: each.id, text: each.name, selected: each.id === entry.id })));
  const required = entry.rows.filter((row) => row.required);
  const done = required.reduce((n, row) => n + row.cells.filter((c) => c.state === "done").length, 0);
  const total = required.reduce((n, row) => n + row.cells.filter((c) => c.state !== "not_needed").length, 0);
  const pending = el("label", { class: "sub" },
    el("input", { type: "checkbox", checked: view.pendingOnly, onchange: (event) => { view.pendingOnly = event.target.checked; showCoverage(); } }),
    " Pending only");
  const head = el("div", { class: "gridhead" }, MOVES.map((m, i) => el("span", { text: view.mode === "other" ? `#${i + 1}` : m })));
  const rows = entry.rows.map((row) => rowView(row, waiting)).filter(Boolean);
  const readyCount = store.ready.length;
  fill($("main"), 
    DATA.errors.length ? el("div", { class: "errors", text: "The content has problems, so these numbers may be wrong: " + DATA.errors.join(" | ") }) : null,
    readyCount ? el("button", { class: "btn", text: `${readyCount} line(s) ready to send`, onclick: showSync }) : null,
    overallView(),
    el("div", { id: "lookup" }), seg, picker,
    view.mode === "company" ? descriptionView(entry) : null,
    el("div", { class: "row" }, el("div", { class: "grow bar" }, el("i", { style: `width:${total ? 100 * done / total : 0}%` })), el("span", { class: "sub", text: `${done} / ${total}` })),
    pending, head, rows.length ? rows : el("div", { class: "sub", text: "Everything required here is written." }),
    view.mode === "other" ? chatView() : null,
    el("div", { class: "tag", text: `Whisper rows: the columns are ${OUTCOMES.join(", ")}; Holds is not needed, as a whisper never says it (D364). A blue cell has a new line or an edit ready or sending, not yet committed. Data from ${DATA.generated}.` + (DATA.chained ? ` ${DATA.chained} lines in a chain are left out of every count.` : "") }),
    companiesView(),
  );
}

// The company's paragraph from the game's Company tab, as written, in a card
// that opens and closes like the report's. None when the company has none.
function descriptionView(company) {
  if (!company.description) return null;
  return el("details", { class: "card", open: view.descriptionOpen, ontoggle: (event) => { view.descriptionOpen = event.currentTarget.open; } },
    el("summary", {}, el("b", { text: "Description" })),
    el("div", { class: "linetext", text: company.description }));
}

// ------------------------------------------------------------ the report
// What the content coverage report showed beside its look-up (D346, D366):
// the totals by kind, and every company's counts. The sums come from the
// data (CoveragePage.kinds); the page only lays them out.

const doneIn = (cells) => cells.filter((c) => c.state === "done").length;
const slotsIn = (cells) => cells.filter((c) => c.state !== "not_needed").length;

function mini(done, total) {
  const state = done === total ? "full" : done === 0 ? "none" : "part";
  return el("span", { class: `mini ${state}`, text: `${done}/${total}` });
}

function overallView() {
  const percent = DATA.required ? Math.round(100 * DATA.done / DATA.required) : 0;
  const summary = el("summary", {},
    el("div", { class: "row" },
      el("b", { text: `${percent}%` }),
      el("div", { class: "grow bar" }, el("i", { style: `width:${percent}%` })),
      el("span", { class: "sub", text: `${DATA.done} / ${DATA.required} · ${DATA.required - DATA.done} pending` })));
  const kinds = DATA.kinds || [];
  const table = el("table", { class: "report" },
    el("tr", {}, el("th", { text: "Kind" }), ["Written", "Required", "Pending"].map((name) => el("th", { class: "num", text: name }))),
    [...kinds.filter((k) => k.required), ...kinds.filter((k) => !k.required)].map((k) => el("tr", { class: k.required ? "" : "optional" },
      el("td", { text: k.required ? k.label : `${k.label} (optional, not counted)` }),
      el("td", { class: "num", text: k.done }), el("td", { class: "num", text: k.total }), el("td", { class: "num", text: k.total - k.done }))));
  return el("details", { class: "card", open: view.kindsOpen, ontoggle: (event) => { view.kindsOpen = event.currentTarget.open; } },
    summary, kinds.length ? table : el("div", { class: "sub", text: "The totals by kind appear after the next save or push." }));
}

// Every company, under its industry. Tapping a row opens it in the grid.
// Tapping a column's header sorts every company by it, most written first;
// again, fewest first; a third time, back under their industries. Sorting is
// only how the table is laid out: the counts are the data's (D367).
function companiesView() {
  const template = DATA.companies[0].rows;
  const open = (mode, id) => {
    view.mode = mode;
    view.subject = id;
    showCoverage();
    $("lookup").scrollIntoView({ behavior: "smooth", block: "start" });
  };
  const totalOf = (company) => {
    const required = company.rows.filter((row) => row.required);
    return [required.reduce((n, r) => n + doneIn(r.cells), 0), required.reduce((n, r) => n + slotsIn(r.cells), 0)];
  };
  const industryName = (id) => (DATA.industries.find((each) => each.id === id) || { name: "" }).name;
  const companyRow = (company, showIndustry) => {
    const [done, total] = totalOf(company);
    return el("tr", { class: "pick", onclick: () => open("company", company.id) },
      el("td", {}, company.name, showIndustry ? el("span", { class: "tag", text: ` ${industryName(company.industry)}` }) : null),
      company.rows.map((row) => el("td", { class: "num" + (row.required ? "" : " optional") }, mini(doneIn(row.cells), slotsIn(row.cells)))),
      el("td", { class: "num" }, mini(done, total)));
  };
  const sort = view.companySort;
  const body = [];
  if (sort) {
    const valueOf = (company) => {
      if (sort.column === "name") return company.name.toLowerCase();
      if (sort.column === "total") return totalOf(company)[0];
      return doneIn(company.rows[sort.column].cells);
    };
    const sign = sort.descending ? -1 : 1;
    const sorted = [...DATA.companies].sort((x, y) => {
      const a = valueOf(x);
      const b = valueOf(y);
      if (a !== b) return (a < b ? -1 : 1) * sign;
      return x.name.localeCompare(y.name);
    });
    body.push(...sorted.map((company) => companyRow(company, true)));
  } else {
    for (const industry of DATA.industries) {
      const own = industry.rows.filter((row) => row.required && row.key !== "industry_news_company_move");
      body.push(el("tr", { class: "pick ind", onclick: () => open("industry", industry.id) },
        el("td", { colspan: template.length + 2 }, industry.name, " ",
          el("span", { class: "tag", text: `(the industry's own slots: ${own.reduce((n, r) => n + doneIn(r.cells), 0)}/${own.reduce((n, r) => n + slotsIn(r.cells), 0)})` }))));
      for (const id of industry.companies) {
        const company = DATA.companies.find((each) => each.id === id);
        if (company) body.push(companyRow(company, false));
      }
    }
  }
  // A header's taps: most first (A to Z for names), then the other way, then
  // back under the industries.
  const header = (label, column, extraClass) => {
    const on = sort && sort.column === column;
    const firstDescending = column !== "name";
    let arrow = "";
    if (on) arrow = sort.descending ? " ▼" : " ▲";
    return el("th", { class: `sortable ${extraClass}` + (on ? " sorted" : ""), title: "Sort by this column",
      onclick: (event) => {
        if (!on) view.companySort = { column, descending: firstDescending };
        else if (sort.descending === firstDescending) view.companySort = { column, descending: !firstDescending };
        else view.companySort = null;
        event.currentTarget.closest("details").replaceWith(companiesView());
      } }, label + arrow);
  };
  return el("details", { class: "card", open: view.companiesOpen, ontoggle: (event) => { view.companiesOpen = event.currentTarget.open; } },
    el("summary", {}, el("b", { text: "Every company" })),
    el("div", { class: "scrollx" }, el("table", { class: "report" },
      el("tr", {}, header("Company", "name", ""),
        template.map((row, index) => header(row.label, index, "num" + (row.required ? "" : " optional"))),
        header("Total", "total", "num")),
      body)),
    el("div", { class: "tag", text: "Tap a row to open it above. Tap a column's name to sort by it: most written first, then fewest, then back by industry. Greyed columns are optional and not counted." }));
}

// Desk-trader chat replies, counted under Other and written on the Chat tab.
function chatView() {
  if (!DATA.chat) return null;
  return el("div", { class: "card" }, el("h3", { text: "Desk-trader chat replies" }),
    DATA.chat.map((role) => el("div", { class: "row" },
      el("span", { class: "chatrole", text: role.role }),
      el("div", { class: "grow bar" }, el("i", { style: `width:${role.slots ? 100 * role.done / role.slots : 0}%` })),
      mini(role.done, role.slots))),
    el("button", { class: "btn", text: "Write chat replies", onclick: showChat }));
}

function rowView(row, waiting) {
  const written = row.cells.filter((c) => c.state === "done").length;
  const slots = row.cells.filter((c) => c.state !== "not_needed").length;
  if (view.pendingOnly && (!row.required || written === slots)) return null;
  return el("div", { class: row.required ? "" : "optional" },
    el("div", { class: "rowlabel" }, el("span", { text: row.label + (row.required ? "" : " (optional)") }), el("span", { class: "tag", text: `${written}/${slots}` })),
    el("div", { class: "grid" }, row.cells.map((cell, index) => {
      const queued = waiting[`${row.key}|${row.subject}|${index}`] || 0;
      const edited = cell.ids.some((id) => waiting.edits.has(id));
      let label = STATE_LABELS[cell.state];
      if (cell.state === "done") label = `✓ ${cell.ids.length}`;
      if (queued) label = cell.state === "done" ? `${label} +${queued}` : `${queued} ready`;
      else if (edited) label = `${label} · edit`;
      // Every cell that is needed opens, even one the page cannot write: the
      // sheet says why, and shows what is already there (D359).
      return el("button", {
        class: `chip s-${cell.state}` + (queued || edited ? " s-queued" : ""), text: label, disabled: cell.state === "not_needed",
        title: cell.ids.join(", "),
        onclick: (event) => { event.currentTarget.classList.add("tapped"); openCell(row, index); },
      });
    })));
}

// The sheet for a tapped cell: what the slot is, and what can be done there.
function openCell(row, index) {
  const cell = row.cells[index];
  const scrim = el("div", { class: "sheet-scrim", onclick: closeSheet });
  const choices = [];
  if (cell.pairs) {
    // A paired cell: one line per market line free to pair, none twice (D361).
    const pending = pendingPairs();
    for (const pair of cell.pairs.filter((id) => !pending.has(id))) {
      const market = DATA.items[pair];
      const name = market ? (market.fields.headline || market.fields.text || pair) : pair;
      choices.push(el("button", { class: "btn primary", text: `Write a line paired with "${name}"`,
        onclick: () => { closeSheet(); openForm({ action: "add", row, index, pair }); } }));
    }
  } else if (cell.slot && cell.slot.kind) {
    choices.push(el("button", { class: "btn primary", text: cell.state === "done" ? "Write another line here" : "Write this line",
      onclick: () => { closeSheet(); openForm({ action: "add", row, index }); } }));
  }
  if (cell.state === "placeholder") {
    for (const id of cell.ids) {
      if (!DATA.items[id]) continue;
      choices.push(el("button", { class: "btn", text: `Replace placeholder ${id}`,
        onclick: () => { closeSheet(); openForm({ action: "edit", id }); } }));
    }
  }
  const sheet = el("div", { class: "sheet" },
    el("div", { class: "row" }, el("span", { class: `chip s-${cell.state}`, style: "padding:0 10px;min-height:26px", text: STATE_LABELS[cell.state] }),
      el("b", { text: `${row.label} · ${columnName(row, index)}` })),
    cell.slot && cell.slot.fixed ? el("div", { class: "pills" }, cell.slot.fixed.split("  ·  ").map((part) => el("span", { class: "pill", text: part }))) : null,
    el("div", { class: "sub", text: cellHelp(cell) }),
    choices.length || (cell.slot && cell.slot.kind && !cell.pairs) ? null : el("div", { class: "sub", text: unwritableHelp(row, cell) }),
    writtenLines(cell),
    ...choices,
    el("button", { class: "btn", text: "Cancel", onclick: closeSheet }));
  document.body.append(scrim, sheet);
}

// Why the page offers no new line for this cell (tools/news_inbox/slot_templates.gd).
function unwritableHelp(row, cell) {
  if (cell.pairs && cell.pairs.length) return "Every market line here free to pair already has a paired line ready or sending.";
  if (cell.pairs) return "A paired line goes with a market news line in the cell above that is aimed at this company and has no paired line yet. There is none, so write that market line first.";
  return "Lines here are written on the PC.";
}

// The market lines a ready or sending line already pairs with: a second line
// for the same one would break the pair, so it is not offered (D361).
function pendingPairs() {
  const sending = store.batches.filter((batch) => batch.state === "sent").flatMap((batch) => batch.lines);
  return new Set([...store.ready, ...sending].map((line) => line.request.slot && line.request.slot.pair).filter(Boolean));
}

// The words of the lines already in a cell, each with Edit (decisions.md
// D359, D360). Every value goes in as text, never as markup.
function writtenLines(cell) {
  const known = cell.ids.filter((id) => DATA.items[id] && !DATA.items[id].placeholder);
  if (!known.length) return null;
  return el("div", { class: "list written" }, known.map((id) => {
    const line = DATA.items[id];
    const fields = line.fields;
    const extras = [];
    if (fields.amount !== undefined && fields.amount !== 0) extras.push(`amount ${fields.amount}`);
    if (fields.plays_once) extras.push("plays once");
    return el("div", {}, el("div", { class: "grow" },
      fields.headline ? el("b", { class: "linetext", text: fields.headline }) : null,
      el("div", { class: "linetext", text: fields.text || "" }),
      el("div", { class: "tag", text: [id, line.book, ...extras].join(" · ") })),
      el("button", { class: "btn", text: "Edit", onclick: () => { closeSheet(); openForm({ action: "edit", id }); } }));
  }));
}

function closeSheet() {
  document.querySelectorAll(".sheet, .sheet-scrim").forEach((node) => node.remove());
  document.querySelectorAll(".chip.tapped").forEach((node) => node.classList.remove("tapped"));
}

function columnName(row, index) {
  if (row.subject_kind === "none") return `#${index + 1}`;
  return row.key === "whisper" ? OUTCOMES[index] : MOVES[index];
}

function subjectName(row) {
  const all = [...DATA.companies, ...DATA.industries];
  const found = all.find((each) => each.id === row.subject);
  return found ? found.name : "Any";
}

function cellHelp(cell) {
  const ids = cell.ids.join(", ");
  switch (cell.state) {
    case "done": return `Written: ${ids}.`;
    case "generic": return `Only a line for any company or industry fits (${ids}). A line of its own counts.`;
    case "placeholder": return `Placeholder text is still in place (${ids}).`;
    case "missing": return "No line fits this slot yet.";
    default: return "Not needed, and not counted.";
  }
}

// ------------------------------------------------------------ the form

// target is one of:
// - {action: "add", row, index, pair?}: a new line for a coverage cell, with
//   the market line it goes with for a paired cell (D361);
// - {action: "edit", id}: any written line (D360);
// - {ready: key}: a line already ready to send, opened again to change it.
function openForm(target) {
  const reopened = target.ready && store.ready.find((each) => each.key === target.ready);
  if (reopened && reopened.request.kind === "chat") { openChatForm(target); return; }
  let request, kind, fixed, tokens, values, draftKey, title;
  if (target.ready) {
    const line = store.ready.find((each) => each.key === target.ready);
    if (!line) return;
    request = line.request;
    const shape = request.action === "add" ? slotOf(request.slot) : DATA.items[request.id];
    if (!shape) return;
    ({ kind, fixed, tokens } = shape);
    values = { ...request.fields };
    draftKey = line.key;
    title = line.label;
  } else if (target.action === "add") {
    const cell = target.row.cells[target.index];
    request = { action: "add", slot: { row: target.row.key, subject: target.row.subject, subject_kind: target.row.subject_kind, cell: target.index } };
    if (target.pair) request.slot.pair = target.pair;
    ({ kind, fixed, tokens } = cell.slot);
    // A new market line starts with its move's amount (D369); still editable.
    values = { ...(cell.slot.defaults || {}) };
    draftKey = `add:${target.row.key}:${target.row.subject}:${target.index}` + (target.pair ? `:${target.pair}` : "");
    title = `${subjectName(target.row)} · ${target.row.label} · ${columnName(target.row, target.index)}`;
  } else {
    const item = DATA.items[target.id];
    // What the page showed: the line is refused if it changed since (D360).
    request = { action: "edit", id: target.id, seen: { ...item.fields } };
    ({ kind, fixed, tokens } = item);
    values = { ...item.fields };
    if (item.placeholder) {
      if ("headline" in values) values.headline = "";
      if ("text" in values) values.text = "";
    }
    const already = store.ready.find((each) => each.key === `edit:${target.id}`);
    if (already) {
      values = { ...already.request.fields };
      if (already.request.seen) request.seen = already.request.seen;
    }
    draftKey = `edit:${target.id}`;
    title = item.placeholder ? `Replace ${target.id}` : `Edit ${target.id}`;
  }
  Object.assign(values, store.draft(draftKey) || {});
  // A draft or saved line from before D369 holds amount 0, which would hide
  // the move's amount. A market line at 0 moves nothing, so 0 means "never
  // set" here: the move's amount takes its place (D370).
  if (request.action === "add" && !values.amount) {
    const defaults = target.ready ? slotOf(request.slot)?.defaults : target.row.cells[target.index].slot.defaults;
    if (defaults && defaults.amount) values.amount = defaults.amount;
  }
  const fields = DATA.owner_fields[kind];
  const inputs = {};
  let lastText = null;
  const saveDraft = () => store.setDraft(draftKey, readFields());
  function readFields() {
    const read = {};
    for (const name of fields) {
      const input = inputs[name];
      if (name === "plays_once") read[name] = input.checked;
      else if (name === "amount") read[name] = input.value === "" ? 0 : Number(input.value);
      else read[name] = input.value;
    }
    return read;
  }
  const body = [];
  for (const name of fields) {
    if (name === "plays_once") {
      inputs[name] = el("input", { type: "checkbox", checked: !!values[name], onchange: saveDraft });
      body.push(el("label", { class: "sub" }, inputs[name], " Plays once a match"));
    } else if (name === "amount") {
      inputs[name] = el("input", { type: "number", step: "1", inputmode: "numeric", value: values[name] ?? 0, oninput: saveDraft, style: "text-align:center" });
      const nudge = (by) => { inputs[name].value = (Number(inputs[name].value) || 0) + by; saveDraft(); };
      body.push(el("div", { class: "field" },
        el("label", { text: "Effect amount (dollars added to the target's price; negative is a fall)" }),
        el("div", { class: "row" }, el("button", { class: "btn", style: "width:52px", text: "−", onclick: () => nudge(-1) }), inputs[name], el("button", { class: "btn", style: "width:52px", text: "+", onclick: () => nudge(1) })),
        el("div", { class: "tag", text: "It fades by half each later year." })));
    } else {
      const multiline = name === "text";
      inputs[name] = el(multiline ? "textarea" : "input", { type: multiline ? null : "text", oninput: saveDraft, onfocus: (event) => { lastText = event.target; } });
      inputs[name].value = values[name] ?? "";
      const optional = kind === "market_news" && name === "text";
      const chips = name === "headline" ? null : el("div", { class: "row", style: "flex-wrap:wrap" }, tokens.map((token) => el("button", {
        class: "tok", text: token, onmousedown: (event) => event.preventDefault(),
        onclick: () => insertToken(lastText && lastText === inputs[name] ? lastText : inputs[name], token, saveDraft),
      })));
      body.push(el("div", { class: "field" },
        el("label", { text: FIELD_LABELS[name] + (optional ? " (optional)" : "") }), inputs[name], chips,
        name === "headline" ? el("div", { class: "tag", text: "No {tokens} in a headline." }) : null));
    }
  }
  const save = el("button", { class: "btn primary", text: target.ready ? "Save changes" : "Save to send later", onclick: () => {
    keepReady(draftKey, title, { ...request, fields: readFields() }, !!target.ready);
    closePanel();
    showTab();
  } });
  const remove = target.ready ? el("button", { class: "btn", text: "Remove from ready", onclick: () => {
    store.ready = store.ready.filter((each) => each.key !== draftKey);
    store.clearDraft(draftKey);
    closePanel();
    showSync();
  } }) : null;
  const pair = request.slot && request.slot.pair;
  openPanel(title, [
    el("div", { class: "pills" }, fixed.split("  ·  ").map((part) => el("span", { class: "pill", text: part })),
      pair ? el("span", { class: "pill", text: `Same year as ${pair}` }) : null,
      el("span", { class: "pill", text: `Book: ${bookOf(request)}` })),
    pair ? pairedWith(pair) : null,
    ...body, save, remove,
    el("div", { class: "tag", text: "Saved lines wait on this device until Send all on the Sync tab. Nothing reaches GitHub before then." }),
  ]);
}

// The market line a paired line goes with, shown above the form for context.
function pairedWith(id) {
  const market = DATA.items[id];
  if (!market) return null;
  return el("div", { class: "card" }, el("div", { class: "tag", text: `Shown in the same year as ${id}:` }),
    market.fields.headline ? el("b", { class: "linetext", text: market.fields.headline }) : null,
    el("div", { class: "linetext sub", text: market.fields.text || "" }));
}

// Where a request's line is written: new lines go to the inbox.
function bookOf(request) {
  if (request.action === "add") return "news_inbox.tres";
  return DATA.items[request.id] ? DATA.items[request.id].book : "?";
}

// The fixed fields and tokens of a slot named in a ready line.
function slotOf(slot) {
  let rows = DATA.global;
  if (slot.subject_kind === "company") rows = (DATA.companies.find((each) => each.id === slot.subject) || { rows: [] }).rows;
  if (slot.subject_kind === "industry") rows = (DATA.industries.find((each) => each.id === slot.subject) || { rows: [] }).rows;
  const row = rows.find((each) => each.key === slot.row && each.subject === slot.subject);
  return row && row.cells[slot.cell] ? row.cells[slot.cell].slot : null;
}

// Puts a line on the ready list. A new line for a cell gets a key of its own,
// so two lines can wait for the same cell; an edit replaces an earlier edit
// of the same id.
function keepReady(draftKey, label, request, reopened) {
  let key = draftKey;
  if (!reopened && request.action === "add") key = `${draftKey}:${crypto.randomUUID().slice(0, 8)}`;
  const ready = store.ready;
  const line = { key, label, request, message: "" };
  const at = ready.findIndex((each) => each.key === key);
  if (at >= 0) ready[at] = line; else ready.push(line);
  store.ready = ready;
  store.clearDraft(draftKey);
}

function insertToken(input, token, after) {
  const start = input.selectionStart ?? input.value.length;
  const end = input.selectionEnd ?? input.value.length;
  input.value = input.value.slice(0, start) + token + input.value.slice(end);
  input.focus();
  input.selectionStart = input.selectionEnd = start + token.length;
  after();
}

// A full-screen page on a phone; the right-hand column on a desktop.
function openPanel(title, children) {
  closePanel();
  const wide = matchMedia("(min-width: 900px)").matches;
  const panel = el("div", { class: "overlay" + (wide ? " docked" : ""), id: "panel" },
    el("div", { class: "appbar" }, el("button", { class: "iconbtn backbtn", text: "←", onclick: closePanel }), el("h1", { text: title })),
    el("div", { class: "main" }, children));
  if (wide) fill($("side"), panel); else document.body.append(panel);
}

function closePanel() {
  const panel = $("panel");
  if (panel) panel.remove();
}

// ------------------------------------------------------------ chat
// Desk-trader chat replies (decisions.md D441). Every kind of reply, with what
// it is for, an example and the slots it can use, comes from the data
// (chat_page_data.gd, chat_help.gd); the page only lays it out.

function chatStrategy(key) {
  return DATA.chat_page.strategies.find((each) => each.key === key) || DATA.chat_page.strategies[0];
}

function chatType(strategyKey, topic, kase) {
  return chatStrategy(strategyKey).types.find((each) => each.topic === topic && each.case === kase);
}

// Which trader type, topic and case a chat request is for, or null when its
// line is gone from the data.
function chatPlace(request) {
  return request.action === "add" ? request.chat_slot : DATA.chat_page.lines[request.id] || null;
}

// The ready and sending lines for one kind of reply.
function chatWaiting(strategyKey, type) {
  const sending = store.batches.filter((batch) => batch.state === "sent").flatMap((batch) => batch.lines);
  const here = (line) => {
    if (line.request.kind !== "chat") return false;
    const place = chatPlace(line.request);
    return place && place.strategy === strategyKey && place.topic === type.topic && place.case === type.case;
  };
  return { ready: store.ready.filter(here), sending: sending.filter(here) };
}

function showChat() {
  view.tab = "chat";
  markNav();
  if (!DATA.chat_page) {
    fill($("main"), el("div", { class: "card" }, el("div", { class: "sub", text: "Chat replies appear here after the News inbox workflow next runs." })));
    return;
  }
  const strategy = chatStrategy(view.strategy);
  view.strategy = strategy.key;
  const picker = el("select", { onchange: (event) => { view.strategy = event.target.value; closePanel(); showChat(); } },
    DATA.chat_page.strategies.map((each) => el("option", {
      value: each.key, selected: each.key === strategy.key,
      text: `${each.key} (${each.types.filter((type) => type.state === "done").length}/${each.types.length})`,
    })));
  const done = strategy.types.filter((type) => type.state === "done").length;
  const total = strategy.types.length;
  const pending = el("label", { class: "sub" },
    el("input", { type: "checkbox", checked: view.chatPendingOnly, onchange: (event) => { view.chatPendingOnly = event.target.checked; showChat(); } }),
    " Pending only");
  const shown = strategy.types.filter((type) => !view.chatPendingOnly || type.state !== "done");
  const readyCount = store.ready.length;
  fill($("main"),
    DATA.errors.length ? el("div", { class: "errors", text: "The content has problems: " + DATA.errors.join(" | ") }) : null,
    readyCount ? el("button", { class: "btn", text: `${readyCount} line(s) ready to send`, onclick: showSync }) : null,
    el("div", { class: "sub", text: "What a StalkleHeads desk trader answers when a player messages it. Pick a kind of trader, then tap a kind of reply." }),
    picker,
    el("div", { class: "card" },
      el("b", { text: `${strategy.key} traders` }),
      el("div", { class: "sub", text: strategy.rule }),
      el("div", { class: "tag", text: `Said by ${strategy.traders.join(", ")}.` })),
    chatRulesView(),
    el("div", { class: "row" }, el("div", { class: "grow bar" }, el("i", { style: `width:${total ? 100 * done / total : 0}%` })), el("span", { class: "sub", text: `${done} / ${total}` })),
    pending,
    shown.length ? shown.map((type) => chatRow(strategy, type)) : el("div", { class: "sub", text: "Every kind of reply here is written." }),
    el("div", { class: "tag", text: `Data from ${DATA.generated}.` }));
}

// How a message gets its reply, the same for every trader.
function chatRulesView() {
  return el("details", { class: "card", open: view.chatRulesOpen, ontoggle: (event) => { view.chatRulesOpen = event.currentTarget.open; } },
    el("summary", {}, el("b", { text: "How a reply is picked" })),
    el("ol", { class: "sub" },
      el("li", { text: "A message that names a company gets a COMPANY reply." }),
      el("li", { text: `Otherwise the first topic with a keyword in the message wins, tried in this order: ${DATA.chat_page.topic_order.join(", ")}.` }),
      el("li", { text: "With neither, it gets a NOT UNDERSTOOD reply." }),
      el("li", { text: "The second part of a kind, such as \"bought\", comes from what happened in the game, not from the player's words." }),
      el("li", { text: "Several lines for one kind take turns: each is said once before any is said again." })));
}

function chatRow(strategy, type) {
  const waiting = chatWaiting(strategy.key, type);
  const count = waiting.ready.length + waiting.sending.length;
  let state = STATE_LABELS[type.state];
  if (type.state === "done") state = `✓ ${type.ids.length}`;
  if (count) state = type.state === "done" ? `${state} +${count}` : `${count} ready`;
  return el("button", { class: "chatrow", onclick: () => openChatForm({ strategy: strategy.key, type }) },
    el("span", { class: "grow" }, el("b", { text: type.label }), el("span", { class: "sub", text: type.when || type.asked })),
    el("span", { class: `chip s-${type.state}` + (count ? " s-queued" : ""), text: state }));
}

// What a kind of reply is for, when it is said, and an example.
function chatHelp(type) {
  return [
    el("div", { class: "card help" }, el("h3", { text: "What it is for" }),
      el("div", { text: type.asked }),
      type.when ? el("div", {}, el("b", { text: "When: " }), type.when) : null,
      type.notes.length ? el("ul", { class: "notes" }, type.notes.map((note) => el("li", { text: note }))) : null,
      type.keywords.length ? el("details", {}, el("summary", { class: "sub", text: `Words that ask it (${type.keywords.length}) ▾` }), el("div", { class: "tag", text: type.keywords.join(", ") })) : null),
    el("div", { class: "card help" }, el("h3", { text: "Example" }),
      el("div", { class: "say", text: `Player: ${type.example.player}` }),
      el("div", { class: "say bot", text: `Trader: ${type.example.reply}` }),
      el("div", { class: "sub", text: `In the game: ${withSamples(type, type.example.reply)}` }),
      el("div", { class: "tag", text: "It shows what kind of answer fits. It is not proposed wording." })),
  ];
}

function withSamples(type, text) {
  return type.slots.reduce((filled, each) => filled.split(each.slot).join(each.sample), text);
}

// What a phone keyboard types for plain quotes, dots and dashes, put back: the
// game shows only plain characters, and one line.
function plainText(text) {
  return text.replace(/[‘’ʼ]/g, "'").replace(/[“”]/g, '"').replace(/…/g, "...")
    .replace(/[–—]/g, "-").replace(/[ \s]+/g, " ").trim();
}

// Why the words cannot be saved, or "". GitHub checks them again with the
// game's own code, which decides.
function chatProblem(type, text) {
  if (!text) return "Write the reply first.";
  const strange = [...text].find((letter) => letter < " " || letter > "~");
  if (strange) return `The game cannot show "${strange}".`;
  const allowed = type.slots.map((each) => each.slot);
  const used = text.match(/\{[^{}]*\}/g) || [];
  const wrong = used.find((slot) => !allowed.includes(slot));
  if (wrong) return `${wrong} is not a slot this kind of reply can use.`;
  const bare = used.reduce((rest, slot) => rest.replace(slot, ""), text);
  if (/[{}]/.test(bare)) return "A { or } is not part of a slot.";
  if (bare.length > DATA.chat_page.max_length) return `The reply is too long: the game cuts it at ${DATA.chat_page.max_length} characters.`;
  return "";
}

// The most characters the words can become once the slots are filled.
function longestChat(text) {
  return (text.match(/\{[^{}]*\}/g) || []).reduce((length, slot) => length - slot.length + (DATA.chat_page.longest[slot] || slot.length), text.length);
}

// The lines a kind of reply has, and those ready or sending, each to change.
function chatLines(strategyKey, type) {
  const waiting = chatWaiting(strategyKey, type);
  const edited = new Set([...waiting.ready, ...waiting.sending].map((line) => line.request.id).filter(Boolean));
  const written = type.ids.filter((id) => !DATA.chat_page.lines[id].placeholder && !edited.has(id));
  if (!written.length && !waiting.ready.length && !waiting.sending.length) return null;
  return el("div", { class: "card help" }, el("h3", { text: "Lines here" }), el("div", { class: "list" },
    written.map((id) => {
      const line = DATA.chat_page.lines[id];
      const extras = [];
      if (line.trader) extras.push(`only ${line.trader}`);
      if (line.conditions.length) extras.push(`only when ${line.conditions.join(", ")}`);
      return el("div", {}, el("div", { class: "grow" }, el("div", { class: "linetext", text: line.text }), el("div", { class: "tag", text: [id, ...extras].join(" · ") })),
        el("button", { class: "btn", text: "Edit", onclick: () => openChatForm({ id }) }));
    }),
    waiting.ready.map((line) => el("div", {}, el("div", { class: "grow" }, el("div", { class: "linetext", text: line.request.fields.text }), el("div", { class: "tag", text: "Ready to send" })),
      el("button", { class: "btn", text: "Change", onclick: () => openChatForm({ ready: line.key }) }))),
    waiting.sending.map((line) => el("div", {}, el("div", { class: "grow" }, el("div", { class: "linetext", text: line.request.fields.text }), el("div", { class: "tag", text: "Being sent" }))))));
}

// target is one of:
// - {strategy, type}: a kind of reply. It writes over the placeholder while
//   there is one, and adds another line after that;
// - {id}: a written line, to change;
// - {ready: key}: a line already ready to send, opened again.
function openChatForm(target) {
  let request, draftKey, title, text = "", strategyKey, type;
  if (target.ready) {
    const line = store.ready.find((each) => each.key === target.ready);
    const place = line && chatPlace(line.request);
    if (!place) return;
    request = line.request;
    strategyKey = place.strategy;
    type = chatType(place.strategy, place.topic, place.case);
    text = request.fields.text;
    draftKey = line.key;
  } else {
    let id = target.id;
    if (!id) {
      const waiting = chatWaiting(target.strategy, target.type);
      const taken = [...waiting.ready, ...waiting.sending].map((line) => line.request.id);
      id = target.type.ids.find((each) => DATA.chat_page.lines[each].placeholder && !taken.includes(each));
    }
    if (id) {
      const line = DATA.chat_page.lines[id];
      strategyKey = line.strategy;
      type = chatType(line.strategy, line.topic, line.case);
      // What the page showed: the line is refused if it changed since.
      request = { kind: "chat", action: "edit", id, seen: { text: line.text } };
      if (!line.placeholder) text = line.text;
      draftKey = `chatedit:${id}`;
    } else {
      strategyKey = target.strategy;
      type = target.type;
      request = { kind: "chat", action: "add", chat_slot: { strategy: strategyKey, topic: type.topic, case: type.case } };
      draftKey = `chat:${strategyKey}:${type.topic}:${type.case}`.toLowerCase();
    }
  }
  if (!type) return;
  title = `${strategyKey} · ${type.label}`;
  const draft = store.draft(draftKey);
  if (draft && draft.text !== undefined) text = draft.text;
  const replaces = request.action === "edit" && DATA.chat_page.lines[request.id].placeholder;
  let heading = "Another line";
  if (target.ready) heading = "Change the line ready to send";
  else if (replaces) heading = "Your reply";
  else if (request.action === "edit") heading = `Edit ${request.id}`;

  const input = el("textarea", { id: "chatText", oninput: () => { store.setDraft(draftKey, { text: input.value }); check(); } });
  input.value = text;
  const reads = el("div", { class: "sub linetext" });
  const length = el("div", { class: "tag" });
  const problem = el("div", { class: "errors", hidden: true });
  const save = el("button", { class: "btn primary", text: target.ready ? "Save changes" : "Save to send later", onclick: () => {
    const words = plainText(input.value);
    if (chatProblem(type, words)) return;
    keepReady(draftKey, title, { ...request, fields: { text: words } }, !!target.ready);
    closePanel();
    showTab();
  } });
  const remove = target.ready ? el("button", { class: "btn", text: "Remove from ready", onclick: () => {
    store.ready = store.ready.filter((each) => each.key !== draftKey);
    store.clearDraft(draftKey);
    closePanel();
    showTab();
  } }) : null;
  function check() {
    const words = plainText(input.value);
    const wrong = chatProblem(type, words);
    const most = longestChat(words);
    const limit = DATA.chat_page.max_length;
    save.disabled = !!wrong;
    problem.hidden = !wrong || !words;
    problem.textContent = wrong;
    reads.textContent = words && !wrong ? `In the game: ${withSamples(type, words)}` : "";
    length.className = most > limit ? "warnbox" : "tag";
    length.textContent = most > limit
      ? `With the longest names this could reach about ${most} characters. The game cuts a reply at ${limit}.`
      : `About ${most} of ${limit} characters at the longest.`;
  }
  const slots = el("div", { class: "slots" }, type.slots.map((each) => el("div", {},
    el("button", { class: "tok", text: each.slot, onmousedown: (event) => event.preventDefault(),
      onclick: () => insertToken(input, each.slot, () => { store.setDraft(draftKey, { text: input.value }); check(); }) }),
    el("span", { class: "sub", text: each.meaning }))));
  openPanel(title, [
    ...chatHelp(type),
    target.ready || target.id ? null : chatLines(strategyKey, type),
    el("div", { class: "field" }, el("label", { for: "chatText", text: heading }), input, reads, problem, length),
    el("div", { class: "card help" }, el("h3", { text: "Slots you can use here" }), slots,
      el("div", { class: "tag", text: "The game swaps each one for the real thing. Tap one to put it in your reply." })),
    save, remove,
    el("div", { class: "tag", text: `Goes in ${chatStrategy(strategyKey).book}. Saved lines wait on this device until Send all on the Sync tab.` }),
  ]);
  check();
}

// ------------------------------------------------------------ sending

// The batch still being written on GitHub, if any. Only one is sent at a
// time: GitHub cancels a second waiting run, which would lose its lines'
// place in the queue.
function batchInFlight() {
  return store.batches.find((batch) => batch.state === "sent") || null;
}

// Sends as many ready lines as fit in one batch. The rest stay ready.
async function sendAll() {
  if (batchInFlight()) return "A batch is still being written. Send again when it finishes.";
  const ready = store.ready;
  if (!ready.length) return "Nothing is ready to send.";
  const id = crypto.randomUUID();
  const lines = [];
  for (const line of ready) {
    if (lines.length >= MAX_BATCH_LINES) break;
    const next = [...lines, { key: line.key, request: line.request }];
    if (JSON.stringify({ lines: next }).length > MAX_BATCH_CHARS) break;
    lines.push({ key: line.key, request: line.request });
  }
  let response;
  try {
    response = await gh(`/repos/${REPO}/actions/workflows/${WORKFLOW}/dispatches`, {
      method: "POST",
      body: JSON.stringify({ ref: "main", inputs: { request_id: id, request: JSON.stringify({ lines }) } }),
    });
  } catch (error) { return "Could not reach GitHub. The lines are still ready."; }
  if (response.status !== 204) return `GitHub refused the batch (${response.status}). The lines are still ready.`;
  const sentKeys = new Set(lines.map((line) => line.key));
  const batch = {
    id, sent: new Date().toISOString(), state: "sent", message: "", commit: "", runUrl: "",
    lines: ready.filter((line) => sentKeys.has(line.key)), results: [],
  };
  store.batches = [batch, ...store.batches];
  store.ready = ready.filter((line) => !sentKeys.has(line.key));
  showBatch(id);
  return "";
}

// Looks for a batch's result, and its run on GitHub. A line that was not
// committed goes back on the ready list with the reason.
async function follow(id) {
  const batches = store.batches;
  const batch = batches.find((each) => each.id === id);
  if (!batch || batch.state !== "sent") return batch;
  try {
    const result = await readDataFile(`results/${id}.json`);
    let run = null;
    const runs = await gh(`/repos/${REPO}/actions/workflows/${WORKFLOW}/runs?event=workflow_dispatch&per_page=30`);
    if (runs.ok) run = (await runs.json()).workflow_runs.find((each) => each.display_title === `News batch ${id}`) || null;
    if (run && String(run.html_url).startsWith("https://github.com/")) batch.runUrl = run.html_url;
    if (result) {
      batch.results = result.lines || [];
      batch.message = result.message;
      batch.commit = result.commit || "";
      batch.state = result.commit ? "done" : "failed";
    } else if (run && run.status === "completed" && Date.now() - Date.parse(run.updated_at) > 60000) {
      batch.state = "failed";
      batch.message = `The run ended (${run.conclusion}) without a result.`;
    }
    if (batch.state !== "sent") returnUnsaved(batch);
    if (batch.state === "done") await loadData().catch(() => {});
  } catch (error) { /* try again next time */ }
  store.batches = batches;
  return batch;
}

function returnUnsaved(batch) {
  const saved = new Set(batch.results.filter((line) => line.ok && batch.commit).map((line) => line.key));
  const ready = store.ready;
  for (const line of batch.lines) {
    if (saved.has(line.key)) continue;
    const result = batch.results.find((each) => each.key === line.key);
    ready.push({ ...line, message: result ? result.message : batch.message });
  }
  store.ready = ready;
}

function showBatch(id) {
  const box = el("div");
  openPanel("Sending", [box]);
  const draw = (batch) => {
    const state = batch.state;
    const finished = state !== "sent";
    const dot = (ok) => ok === null ? el("div", { class: "dot run" }) : ok ? el("div", { class: "dot ok", text: "✓" }) : el("div", { class: "dot bad", text: "!" });
    fill(box, 
      el("div", { class: "card" },
        el("div", { class: "step" }, dot(true), el("div", {}, el("b", { text: "Sent" }), el("div", { class: "sub", text: `${batch.lines.length} line(s) handed to GitHub.` }))),
        el("div", { class: "step" }, dot(finished ? state === "done" : null), el("div", {},
          el("b", { text: finished ? (state === "done" ? "Committed to main" : "Not committed") : "Writing and checking in Godot" }),
          el("div", { class: "sub", text: finished ? batch.message : "Each line is built with the game's own code, then checked: no new content errors, nothing else changed, its cell now counts. Usually a few minutes; you can leave this page." })))),
      el("div", { class: "card" }, el("h3", { text: "Lines" }), el("div", { class: "list" }, batch.lines.map((line) => {
        const result = batch.results.find((each) => each.key === line.key);
        const ok = result ? result.ok && !!batch.commit : (finished ? false : null);
        return el("div", {}, dot(ok), el("div", { class: "grow" },
          el("div", { text: line.label }),
          el("div", { class: "sub", text: line.request.fields.headline || line.request.fields.text || "" }),
          result ? el("div", { class: "sub mono", text: result.message }) : null));
      }))),
      finished && batch.lines.some((line) => !batch.results.find((each) => each.key === line.key && each.ok && batch.commit))
        ? el("div", { class: "warnbox", text: "Lines not committed are back on the ready list with the reason, to change and send again." }) : null,
      batch.runUrl ? el("a", { class: "btn", href: batch.runUrl, target: "_blank", rel: "noopener", text: "See the run on GitHub" }) : null,
      finished ? el("button", { class: "btn primary", text: "Back to sync", onclick: () => { closePanel(); showSync(); } }) : null,
    );
  };
  const tick = async () => {
    const batch = await follow(id);
    if (!batch || !$("panel")) return;
    draw(batch);
    if (batch.state === "sent") setTimeout(tick, POLL_MS);
  };
  draw(store.batches.find((each) => each.id === id));
  setTimeout(tick, POLL_MS);
}

// ------------------------------------------------------------ sync

async function showSync() {
  view.tab = "sync";
  markNav();
  const flying = batchInFlight();
  if (flying) await follow(flying.id);
  const ready = store.ready;
  const inFlight = batchInFlight();
  const inbox = Object.entries(DATA.items).filter(([, item]) => item.book === "news_inbox.tres");
  const message = el("div");
  const send = el("button", { class: "btn primary", text: `Send all (${ready.length})`, disabled: !ready.length || !!inFlight, onclick: async () => {
    send.disabled = true;
    const problem = await sendAll();
    if (problem) { fill(message, el("div", { class: "errors", text: problem })); send.disabled = false; }
  } });
  const dot = (state) => state === "done" ? el("div", { class: "dot ok", text: "✓" }) : state === "failed" ? el("div", { class: "dot bad", text: "!" }) : el("div", { class: "dot run" });
  fill($("main"), 
    el("div", { class: "card" }, el("h2", { text: `Ready to send (${ready.length})` }),
      ready.length ? el("div", { class: "list" }, ready.map((line) => el("div", {},
        el("div", { class: "grow" },
          el("div", { text: line.label }),
          el("div", { class: "sub", text: line.request.fields.headline || line.request.fields.text || "" }),
          line.message ? el("div", { class: "errors", text: line.message }) : null),
        el("button", { class: "btn", text: "Change", onclick: () => openForm({ ready: line.key }) })))) : el("div", { class: "sub", text: "Nothing yet. Save lines from the Coverage or Chat tab." }),
      el("div", { style: "height:10px" }), send, message,
      inFlight ? el("div", { class: "tag", text: "A batch is still being written; Send all waits for it." }) : null),
    el("div", { class: "card" }, el("h2", { text: "Sent from this device" }),
      store.batches.length ? el("div", { class: "list" }, store.batches.map((batch) => el("div", {},
        dot(batch.state),
        el("div", { class: "grow" },
          el("div", { text: `${batch.lines.length} line(s) · ${new Date(batch.sent).toLocaleString()}` }),
          el("div", { class: "sub", text: batch.state === "sent" ? "Being written." : batch.message })),
        el("button", { class: "btn", text: "Open", onclick: () => showBatch(batch.id) })))) : el("div", { class: "sub", text: "Nothing yet." })),
    el("div", { class: "card" }, el("h2", { text: `In news_inbox.tres (${inbox.length})` }),
      el("div", { class: "sub", text: "Committed lines wait in this book until File away in the editor's News Flow tab." }),
      el("div", { class: "list" }, inbox.map(([id, item]) => el("div", {},
        el("div", { class: "grow" }, el("div", { class: "mono", text: id }), el("div", { class: "sub", text: item.fields.headline || item.fields.text || "" })),
        el("button", { class: "btn", text: "Edit", onclick: () => openForm({ action: "edit", id }) }))))),
    el("div", { class: "card" }, el("h2", { text: "On your PC" }),
      el("div", { class: "sub", text: "1. Close Godot. 2. In PowerShell, in the project folder, run:" }),
      el("code", { class: "cmd", text: "powershell -ExecutionPolicy Bypass -File .\\tools\\news_inbox\\pull.ps1" }),
      el("div", { class: "sub", text: "3. Open the project again." })),
    el("button", { class: "btn", text: "Sign out of this device", onclick: signOut }),
  );
}

// ------------------------------------------------------------ start

function markNav() {
  $("navCoverage").classList.toggle("on", view.tab === "coverage");
  $("navChat").classList.toggle("on", view.tab === "chat");
  $("navSync").classList.toggle("on", view.tab === "sync");
}

// Draws the tab the owner is on again.
function showTab() {
  if (view.tab === "sync") showSync();
  else if (view.tab === "chat") showChat();
  else showCoverage();
}

async function start() {
  $("navbar").hidden = false;
  $("refreshBtn").hidden = false;
  fill($("main"), el("div", { class: "sub", text: "Loading…" }));
  try { await loadData(); } catch (error) {
    fill($("main"), el("div", { class: "errors", text: error.message }), el("button", { class: "btn", text: "Sign out", onclick: signOut }));
    return;
  }
  showCoverage();
}

$("navCoverage").onclick = () => { closePanel(); showCoverage(); };
$("navChat").onclick = () => { closePanel(); showChat(); };
$("navSync").onclick = () => { closePanel(); showSync(); };
$("refreshBtn").onclick = async () => { await loadData().catch(() => {}); showTab(); };

// Never inside another site's frame, where it could be overlaid and tapped
// through. A frame-ancestors policy would do this, but GitHub Pages cannot send
// one: it only works as a header.
if (window.top !== window.self) {
  document.body.textContent = "This page does not run inside a frame.";
} else if (store.token && REPO) {
  start();
} else {
  showSignIn();
}
