import { get, post, demo, isDemo } from './server.js';
import { symbol, SEAL, INK, tally } from './symbols.js';
import { foldAndDrop } from './fold.js';

const view = document.querySelector('#view');
const still = matchMedia('(prefers-reduced-motion: reduce)');
document.body.insertAdjacentHTML('beforeend', INK);

// Small tools -------------------------------------------------------------------

const safe = (value) => String(value ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
class Raw { constructor(text) { this.text = text; } }
const raw = (text) => new Raw(text);
// html`<p>${name}</p>` escapes every value, unless it is html itself
function html(strings, ...values) {
  const show = (v) => (v instanceof Raw ? v.text : Array.isArray(v) ? v.map(show).join('') : v === false || v == null ? '' : safe(v));
  return raw(strings.reduce((text, part, i) => text + show(values[i - 1]) + part));
}

const count = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;
const when = (iso, withTime = true) => new Intl.DateTimeFormat('en-GB', {
  day: 'numeric', month: 'long', ...(withTime ? { hour: 'numeric', minute: '2-digit', hour12: true } : { year: 'numeric' }),
}).format(new Date(iso)).replace(' at ', ', ').replace(/\b(am|pm)\b/, (x) => x.toUpperCase());
const firstName = (name) => name.split(' ')[0];

let toastTimer;
function toast(text) {
  const el = document.querySelector('#toast');
  el.textContent = text;
  el.classList.add('on');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('on'), 6000);
}

let state = { me: null, elections: [], departments: [], symbols: [] };
async function refresh() {
  state = await get('hello');
  const { me } = state;
  document.querySelector('#who').innerHTML = me
    ? html`<span>${me.name}</span><button class="link" data-do="sign-out">Sign out</button>`.text : '';
}

// The ballot box ------------------------------------------------------------------

let box = null, boxFor = null, can3D;
function graphics() {
  const gl = document.createElement('canvas').getContext('webgl2');
  gl?.getExtension('WEBGL_lose_context')?.loseContext();
  return Boolean(gl);
}
async function showBox(room, election) {
  const canvas = room.querySelector('canvas'), spot = room.querySelector('.box-spot');
  can3D ??= graphics();
  if (!can3D) return room.classList.add('flat'); // a picture of the same room
  try {
    const { createBox } = await import('./box.js');
    await Promise.all([document.fonts.load('800 40px Besley'), document.fonts.load('600 40px "Libre Franklin"')]);
    if (!canvas.isConnected) return;
    box?.dispose();
    box = createBox(canvas, { title: election.title, votes: election.voted, papers: election.papers, still: still.matches });
    boxFor = canvas;
    // The green paint starts behind the sheet of paper, so the headline stays on white.
    const paper = room.querySelector('.register, .inked, .papers, .buttons');
    const fit = () => {
      const a = paper?.getBoundingClientRect(), b = spot.getBoundingClientRect(), top = room.getBoundingClientRect().top;
      box.fit(spot, (a && a.right <= b.left + 1 ? a.top + 52 : b.top + b.height * 0.36) - top);
    };
    fit();
    room.classList.add('live');
    new ResizeObserver(() => { if (canvas.isConnected && boxFor === canvas) fit(); }).observe(room);
  } catch {
    room.classList.add('flat');
  }
}
addEventListener('pointermove', (e) => { if (boxFor?.isConnected) box.look(e.clientX / innerWidth * 2 - 1); }, { passive: true });

// Vote ----------------------------------------------------------------------------

const DEMO_STUDENTS = [
  ['011221005', 'Tasnima', "hasn't voted yet"],
  ['011221001', 'Sadia', 'has already voted'],
  ['011221006', 'Shakib', "hasn't been checked by an officer"],
];

const room = (left, side = '') => html`
  <section class="room ${side}">
    <div class="wall" aria-hidden="true"></div>
    <canvas aria-hidden="true"></canvas>
    <div class="room-in">${left}<div class="box-spot"></div></div>
  </section>`;

const signIn = () => html`
  <form class="register" data-form="sign-in">
    <h2>Sign the register</h2>
    <label><span>Student ID</span><input name="code" inputmode="numeric" autocomplete="username" maxlength="9" required></label>
    <label><span>Password</span><input name="password" type="password" autocomplete="current-password" required></label>
    <p class="problem" role="alert"></p>
    <button class="main">Get my ballot papers</button>
    <p class="small">First time here? <a href="#/register">Register as a student</a></p>
    ${isDemo && html`<div class="borrow"><p>No ID? Borrow a demo student:</p>
      ${DEMO_STUDENTS.map(([code, name, note]) => html`<button type="button" class="link" data-do="borrow" data-code="${code}">${name}</button> <span>${note}</span><br>`)}
    </div>`}
  </form>`;

const paper = ({ id, title, lines }, n, election, chosen = {}) => html`
  <fieldset class="paper p${n % 5}" id="paper-${id}">
    <legend><small>${election.title}</small>${title}</legend>
    ${lines.map((line) => html`
      <label class="line">
        ${raw(symbol(line.symbol))}
        <span class="name">${line.name}${line.dept && html` <small>${line.dept}</small>`}</span>
        <input type="radio" name="paper-${id}" value="${line.id}" ${raw(chosen[id] === line.id ? 'checked' : '')}>
        <span class="stamp" style="--turn:${(line.id * 47) % 60 - 30}deg">${raw(SEAL)}</span>
      </label>`)}
  </fieldset>`;

const finger = raw(`<svg class="finger" viewBox="0 0 90 120" role="img" aria-label="A finger with an ink mark"><path d="M14 120V46C14 20 26 6 45 6s31 14 31 40v74" fill="#b9825a"/><path d="M14 120V46C14 20 26 6 45 6" fill="none" stroke="#8f5f3e" stroke-width="2.500"/><path d="M26 42c0-15 7-25 19-25s19 10 19 25c0 9-3 15-7 17-7 3-17 3-24 0-4-2-7-8-7-17z" fill="#ecc3a6"/><path d="M23 52c8 7 34 8 45-1 3 9 1 20-5 24-9 5-26 5-35 0-6-4-8-14-5-23z" fill="#4a1f9e" opacity=".9" filter="url(#ink)"/><path d="M27 96c10 4 26 4 36 0M29 102c9 3 23 3 32 0" fill="none" stroke="#8f5f3e" stroke-width="2"/></svg>`);

let seenTables = null;
async function votePage() {
  const { me } = state;
  const open = state.elections.filter((e) => e.state === 'OPEN');
  const student = me?.kind === 'student' ? me : null;
  const election = open.find((e) => !student?.voted.includes(e.id)) ?? open[0];

  if (!election) {
    const next = state.elections.filter((e) => e.state === 'UPCOMING').at(-1);
    const last = state.elections.find((e) => e.state === 'CLOSED');
    view.innerHTML = room(html`<div class="lead"><h1>${next ? 'Voting opens soon' : 'Nothing to vote on today'}</h1>
      <p>${next ? `${next.title} opens on ${when(next.opens)}.` : last ? html`The last count is in: <a href="#/results/${last.id}">${last.title}</a>.` : 'An officer has to publish an election first.'}</p>
      ${isDemo && html`<p><button class="main" data-do="reset">Start the demo again</button></p>`}</div>`).text;
    showBox(view.querySelector('.room'), next ?? last ?? { title: 'Student council', voted: 0, papers: 1 });
    return 'Vote';
  }

  if (!student) {
    view.innerHTML = html`${room(html`<div class="lead">
        <h1>One student, one vote, and nobody can see yours</h1>
        <p>${election.title} is open until ${when(election.closes)}. ${count(election.voted, 'student')} of ${election.can_vote} ${election.voted === 1 ? 'has' : 'have'} voted.</p>
        ${signIn()}
      </div>`)}${explain()}`.text;
    showBox(view.querySelector('.room'), election);
    return 'Vote';
  }

  if (student.voted.includes(election.id)) {
    view.innerHTML = html`${room(html`<div class="lead">
        <h1>Your vote is in the box, ${firstName(student.name)}</h1>
        <div class="inked">${finger}<p>${count(election.papers, 'paper')}, folded, among ${election.voted * election.papers}.
          Nobody can find yours again, and that includes this database. There is no receipt either: a receipt could be sold.</p></div>
        <p class="buttons"><button class="main" data-do="sign-out">Next voter</button>
          ${isDemo && html`<button class="second" data-do="skip" data-id="${election.id}">Skip to closing time and count</button>`}</p>
      </div>`)}${isDemo && whatIsStored(election)}`.text;
    showBox(view.querySelector('.room'), election);
    return 'Your vote is in the box';
  }

  if (!student.checked) {
    view.innerHTML = room(html`<div class="lead">
        <h1>${firstName(student.name)}, an officer has to check you first</h1>
        <p>You are registered, but nobody has compared your student ID with the university's list yet. Until then you get no papers.</p>
        <p class="buttons">${isDemo ? html`<button class="main" data-do="be-officer">Be the officer and check ${firstName(student.name)}</button>` : ''}
          <button class="second" data-do="sign-out">Sign out</button></p>
      </div>`).text;
    showBox(view.querySelector('.room'), election);
    return 'Waiting for an officer';
  }

  const { papers } = await get('papers', { election: election.id });
  view.innerHTML = room(html`<form class="booth" data-form="vote" data-election="${election.id}">
      <h1>${firstName(student.name)}, stamp one box on each paper</h1>
      <div class="papers">${papers.map((one, n) => paper(one, n, election))}</div>
      <p class="problem" role="alert"></p>
      <p class="buttons"><button class="main">Fold them and drop them in</button> <span>You can't change your vote after this.</span></p>
    </form>`, 'voting').text + standing(papers).text;
  showBox(view.querySelector('.room'), election);
  return 'Your ballot papers';
}

const standing = (papers) => html`<section class="how"><h2>Who is standing</h2><div class="standing">
  ${papers.map((one) => html`<div><h3>${one.title}</h3><ul>${one.lines.filter((l) => !l.none).map((l) => html`
    <li>${raw(symbol(l.symbol))}<div><strong>${l.name}</strong>${l.pledge}</div></li>`)}</ul></div>`)}</div></section>`;

const explain = () => html`
  <section class="how">
    <h2>How a database can keep a secret</h2>
    <div class="two-lists">
      <div class="sheet"><h3>turnout</h3><p>Who has voted.</p>
        <table><thead><tr><th>election</th><th>student</th></tr></thead><tbody>
        <tr><td>2</td><td>011221001</td></tr><tr><td>2</td><td>011221002</td></tr><tr><td>2</td><td>011221003</td></tr></tbody></table></div>
      <p class="tear">No column joins these two lists. Ask MySQL who voted for whom and it answers that there is no such column.</p>
      <div class="sheet"><h3>ballots</h3><p>What was chosen.</p>
        <table><thead><tr><th>random number</th><th>candidate</th></tr></thead><tbody>
        <tr><td>1f0c77e2…</td><td>16</td></tr><tr><td>5a9be310…</td><td>13</td></tr><tr><td>c44d01b6…</td><td>18</td></tr></tbody></table></div>
    </div>
    <p>The key of the first list allows one signature for each student. The second list may never hold more papers than there are signatures.
      Both are saved in one step, or neither is. <a href="#/cheat">Try to get around it</a> or <a href="#/database">look at the tables</a>.</p>
  </section>`;

function whatIsStored(election) {
  const tables = demo.tables(election.id);
  const mine = state.me.code;
  return html`<section class="how">
    <h2>What the database just wrote down</h2>
    <div class="two-lists">
      <div class="sheet"><h3>turnout</h3><p>${count(tables.turnout.length, 'signature')}. Yours is marked.</p>
        <div class="scroll" tabindex="0" role="region" aria-label="turnout"><table><thead><tr><th>election</th><th>student</th></tr></thead><tbody>
        ${[...tables.turnout].reverse().map((row) => html`<tr class="${row.student === mine ? 'mine' : ''}"><td>${row.election_id}</td><td>${row.student}</td></tr>`)}</tbody></table></div></div>
      <p class="tear">Your papers are somewhere in the second list. Its order is random and it holds no names and no times, so you can't point to them and neither can anyone else.</p>
      <div class="sheet"><h3>ballots</h3><p>${count(tables.ballots.length, 'paper')}. Which are yours?</p>
        <div class="scroll" tabindex="0" role="region" aria-label="ballots"><table><thead><tr><th>random number</th><th>candidate</th></tr></thead><tbody>
        ${tables.ballots.map((row) => html`<tr><td>${row.ballot_id.slice(0, 14)}…</td><td>${row.candidate_id}</td></tr>`)}</tbody></table></div></div>
    </div></section>`;
}

// Register ------------------------------------------------------------------------

function registerPage() {
  view.innerHTML = html`<section class="page narrow"><h1>Register as a student</h1>
    <p>An officer compares this with the university's list before you can vote.</p>
    <form class="form" data-form="register">
      <label><span>Student ID</span><input name="code" inputmode="numeric" maxlength="9" required placeholder="9 digits"></label>
      <label><span>Full name</span><input name="name" autocomplete="name" maxlength="80" required></label>
      <label><span>Email address</span><input name="email" type="email" autocomplete="email" maxlength="120" required></label>
      <label><span>Department</span><select name="dept" required><option value="">Choose one</option>
        ${state.departments.map((d) => html`<option value="${d.code}">${d.name}</option>`)}</select></label>
      <label><span>Password</span><input name="password" type="password" autocomplete="new-password" minlength="8" required></label>
      <p class="problem" role="alert"></p>
      <button class="main">Register</button>
      ${isDemo && html`<p class="small">This is a demo. What you type stays in this browser.</p>`}
    </form></section>`.text;
  return 'Register as a student';
}

// Results -------------------------------------------------------------------------

async function resultsPage(id) {
  const election = state.elections.find((e) => e.id === Number(id)) ?? state.elections.find((e) => e.state === 'CLOSED') ?? state.elections[0];
  if (!election) {
    view.innerHTML = html`<section class="page"><h1>No results yet</h1><p>There has been no election.</p></section>`.text;
    return 'Results';
  }
  const tabs = html`<nav class="tabs" aria-label="Elections">${state.elections.map((e) => html`
    <a href="#/results/${e.id}" ${raw(e.id === election.id ? 'aria-current="true"' : '')}>${e.title}</a>`)}</nav>`;

  if (election.state !== 'CLOSED') {
    view.innerHTML = html`<section class="page"><h1>${election.title}</h1>${tabs}
      <div class="sealed"><h2>The box is still shut</h2>
        <p>${election.state === 'UPCOMING' ? `Voting opens on ${when(election.opens)}.` : `Voting ends on ${when(election.closes)}. Until then MySQL has no count to show: the view behind this page is empty, for officers too.`}</p>
        <p>${count(election.voted, 'student')} of ${election.can_vote} ${election.voted === 1 ? 'has' : 'have'} voted so far.</p>
        ${isDemo && election.state === 'OPEN' && html`<p><button class="main" data-do="skip" data-id="${election.id}">Skip to closing time and count</button></p>`}</div></section>`.text;
    return election.title;
  }

  const { papers, departments } = await get('results', { election: election.id });
  const verdict = { ELECTED: 'Elected', TIED: 'Tied', 'NOBODY ELECTED': 'Nobody elected' };
  view.innerHTML = html`<section class="page"><h1>${election.title}</h1>${tabs}
    <p class="intro">${count(election.voted, 'signature')} in the register, ${election.voted} papers for each position in the box.
      ${Math.round(election.voted / election.can_vote * 100)}% of ${election.can_vote} students voted.</p>
    ${papers.map((one, n) => html`<article class="count p${n % 5}">
      <h2>${one.title}</h2>
      <ol>${[...one.lines].sort((a, b) => a.none - b.none || b.votes - a.votes).map((line) => html`<li class="${line.outcome ? 'top' : ''}">
        <span class="who-is">${raw(symbol(line.symbol))}<span>${line.name}${line.dept && html` <small>${line.dept}</small>`}</span></span>
        ${raw(tally(line.votes))}
        <strong>${line.votes}<span class="sr"> votes</span></strong>
        <span class="verdict">${line.outcome && html`${raw(SEAL)}<b>${verdict[line.outcome]}</b>`}</span></li>`)}</ol>
      ${one.lines.some((l) => l.outcome === 'TIED') && html`<p>A tie at the top: this position needs a second round.</p>`}
      ${one.lines.some((l) => l.outcome === 'NOBODY ELECTED') && html`<p>"None of these" won, so the position stays empty until a new election.</p>`}
    </article>`)}
    <h2>Who came to vote</h2>
    <table class="list"><thead><tr><th>Department</th><th class="n">Voted</th><th class="n">Could vote</th></tr></thead>
      <tbody>${departments.map((d) => html`<tr><td>${d.name}</td><td class="n">${d.voted}</td><td class="n">${d.can_vote}</td></tr>`)}</tbody></table>
    ${isDemo && election.id !== 1 && html`<p><button class="second" data-do="reset">Start the demo again</button></p>`}
  </section>`.text;
  return election.title;
}

// Try to cheat --------------------------------------------------------------------

let attempts = null;
async function cheatPage() {
  attempts ??= await (await fetch('attempts.json')).json();
  view.innerHTML = html`<section class="page"><h1>Try to cheat</h1>
    <p class="intro">You are root. You can type any SQL you like. Pick something to try, and read what MySQL 8.4 said when the project's tests ran the same line.</p>
    <ol class="attempts">${attempts.map((a, i) => html`<li><button data-do="try" data-n="${i}" aria-expanded="false" aria-controls="try-${i}">${a.title}</button>
      <div class="reply" id="try-${i}" hidden></div></li>`)}</ol>
    <h2>What root could still do</h2>
    <p>Someone who owns the server can remove a trigger and then change a row. MySQL can't stop its owner, but the change shows:
      papers no longer match signatures, or the chain of fingerprints in the log breaks at that entry. The tests do exactly this and check that it is noticed.
      Officers write the log's last fingerprint on the signed result sheet, so rewriting the whole chain shows too.</p>
    <p>And someone with the disk itself, or MySQL's binary log, could work out which rows were written together. A real election should run on a machine that one person alone can't open.</p>
  </section>`.text;
  return 'Try to cheat';
}

async function tryIt(button) {
  const a = attempts[button.dataset.n], out = document.getElementById(`try-${button.dataset.n}`);
  const opening = out.hidden;
  button.setAttribute('aria-expanded', opening);
  out.hidden = !opening;
  if (!opening) return;
  const answer = a.code === null ? a.reply : `ERROR ${a.code} (${a.state}): ${a.reply}`;
  out.innerHTML = html`<pre><code>${a.as ? `-- connected as ${a.as}\n` : ''}${a.sql}</code>\n<samp></samp></pre>
    <p class="why" hidden><span class="refused">${a.code === null ? 'Nothing' : 'Refused'}</span>${a.by}.</p>`.text;
  const samp = out.querySelector('samp'), why = out.querySelector('.why');
  if (!still.matches) await new Promise((done) => setTimeout(done, 420));
  samp.textContent = answer;
  why.hidden = false;
}

// Database ------------------------------------------------------------------------

const RULES = [
  ['One vote for each student', 'Primary key (election_id, voter_id) on turnout'],
  ['The vote is secret', 'turnout and ballots share no column, and ballots have random keys'],
  ['A vote counts completely or not at all', 'One transaction in the procedure cast_ballot'],
  ['Voting only between opening and closing', 'Triggers that read the real clock, which SET timestamp cannot move'],
  ['Only checked students vote or stand', 'Triggers on turnout and candidates'],
  ['The paper is the same for everyone', 'Triggers that freeze positions and candidates after publishing'],
  ['No early counting', 'The view v_results has no rows until the election has closed'],
  ['What happened stays written down', 'audit_log: each entry carries the SHA-256 of the one before it'],
  ['The website can only do what it needs', 'Its MySQL account calls 16 procedures and reads 10 views and lists'],
];

function databasePage() {
  view.innerHTML = html`<section class="page"><h1>The database</h1>
    <p class="intro">Twelve tables in third normal form, and a thirteenth that stays empty to block TRUNCATE. Nothing that can be worked out is stored: whether an election is open comes from the clock, and the count comes from the papers.</p>
    <div class="scroll er" tabindex="0" role="region" aria-label="Diagram of the tables"><img src="img/tables.svg" width="1200" height="820" alt="Entity relationship diagram. Departments have voters. Officers create elections. An election has positions, and a position has candidates, who are voters with a symbol. Turnout joins elections and voters. Ballots point only to candidates. The audit log stands alone."></div>
    <h2>Which rule is kept by what</h2>
    <table class="list"><tbody>${RULES.map(([rule, by]) => html`<tr><th scope="row">${rule}</th><td>${by}</td></tr>`)}</tbody></table>
    <h2>Run it on your own MySQL</h2>
    <p>It works on MySQL 8.0 and 8.4 and on MariaDB, which is what XAMPP installs.</p>
    <pre><code>mysql -u root -p &lt; sql/install.sql
php -S localhost:8000 -t web</code></pre>
    <p>With XAMPP: import <code>sql/install.sql</code> in phpMyAdmin, then copy the <code>web</code> folder into <code>htdocs</code>.
      ${isDemo ? html`GitHub Pages can't run MySQL, so this page uses a JavaScript copy of the rules. The tests send the same 115 requests to the copy and to the real database, and every answer has to be equal.`
        : 'This page is talking to your MySQL server right now.'}</p>
  </section>`.text;
  return 'The database';
}

// Officers ------------------------------------------------------------------------

const EVENTS = {
  VOTED: 'Voted', REGISTERED: 'Registered', 'STUDENT CHECKED': 'Checked a student', 'CHECK REMOVED': 'Removed a check',
  'ELECTION DRAFTED': 'Drafted an election', 'ELECTION PUBLISHED': 'Published an election', 'ELECTION WITHDRAWN': 'Withdrew an election',
  'DRAFT DELETED': 'Deleted a draft', 'LOG STARTED': 'Started the log',
};
const STATES = { DRAFT: 'Draft', UPCOMING: 'Published, not open yet', OPEN: 'Open', CLOSED: 'Closed' };

async function deskPage() {
  const { me } = state;
  if (me?.kind !== 'officer') {
    view.innerHTML = html`<section class="page narrow"><h1>Officers' desk</h1>
      <p>Check students, prepare ballot papers and read the log.</p>
      <form class="form" data-form="officer-sign-in">
        <label><span>User name</span><input name="username" autocomplete="username" maxlength="40" required></label>
        <label><span>Password</span><input name="password" type="password" autocomplete="current-password" required></label>
        <p class="problem" role="alert"></p>
        <button class="main">Sign in</button>
        ${isDemo && html`<div class="borrow"><p>In the demo:</p>
          <button type="button" class="link" data-do="borrow-officer" data-name="admin" data-password="admin123">Chief officer</button> <span>can publish</span><br>
          <button type="button" class="link" data-do="borrow-officer" data-name="officer" data-password="officer123">Polling officer</button> <span>can prepare, not publish</span></div>`}
      </form></section>`.text;
    return "Officers' desk";
  }

  const desk = await get('desk');
  const waiting = desk.students.filter((s) => !s.checked);
  const ok = desk.check.written === desk.check.found && !desk.check.broken && desk.check.end_matches;
  view.innerHTML = html`<section class="page"><h1>Officers' desk</h1>

    <h2>Students to check</h2>
    ${waiting.length ? html`<table class="list"><thead><tr><th>Student ID</th><th>Name</th><th class="wide">Email</th><th class="wide">Department</th><th></th></tr></thead>
      <tbody>${waiting.map((s) => html`<tr><td>${s.code}</td><td>${s.name}</td><td class="wide">${s.email}</td><td class="wide">${s.dept}</td>
        <td class="n"><button class="second" data-do="check" data-id="${s.id}" aria-label="Mark ${s.name} as checked">Mark as checked</button></td></tr>`)}</tbody></table>`
      : html`<p>Everyone who registered has been checked.</p>`}
    <p class="small">${count(desk.students.length - waiting.length, 'student')} can vote.</p>

    <h2>Elections</h2>
    ${desk.elections.map((e) => html`<article class="election" id="election-${e.id}">
      <header><h3>${e.title}</h3><p>${STATES[e.state]}. ${when(e.opens)} to ${when(e.closes)}.</p></header>
      ${e.state === 'DRAFT' ? draft(e, me, desk.students) : html`
        <table class="list"><thead><tr><th>Position</th><th class="n">Signatures</th><th class="n">Papers</th><th></th></tr></thead>
          <tbody>${e.box.map((b) => html`<tr><td>${b.title}</td><td class="n">${b.signatures}</td><td class="n">${b.papers}</td>
            <td>${b.signatures === b.papers ? 'They match' : html`<strong class="bad">They don't match</strong>`}</td></tr>`)}</tbody></table>
        <p class="buttons">${e.state === 'UPCOMING' && me.chief && html`<button class="second" data-do="withdraw" data-id="${e.id}">Withdraw it to make changes</button>`}
          ${e.state === 'CLOSED' && html`<a class="second" href="#/results/${e.id}">See the count</a><button class="second" data-do="csv" data-id="${e.id}">Download as CSV</button>`}</p>`}
    </article>`)}

    <details class="new"><summary>Plan a new election</summary>
      <form class="form" data-form="new-election">
        <label><span>Name</span><input name="title" maxlength="120" required placeholder="Robotics club committee"></label>
        <label><span>What it is for</span><input name="description" maxlength="400"></label>
        <label><span>Opens</span><input name="opens" type="datetime-local" required></label>
        <label><span>Closes</span><input name="closes" type="datetime-local" required></label>
        <p class="problem" role="alert"></p><button class="main">Save as a draft</button></form></details>

    <h2>The log</h2>
    <p class="${ok ? 'good' : 'bad'}">${ok ? `All ${desk.check.written} entries are there and unchanged.` : `The log has been tampered with: ${desk.check.broken} broken, ${desk.check.written - desk.check.found} missing.`}</p>
    <p>Write this fingerprint on the signed result sheet: <code class="seal-code">${desk.check.seal.match(/.{8}/g).join(' ')}</code></p>
    <div class="scroll" tabindex="0" role="region" aria-label="The log"><table class="list"><thead><tr><th class="n">No.</th><th>When</th><th>Who</th><th>What</th><th class="wide">Detail</th></tr></thead>
      <tbody>${desk.log.map((l) => html`<tr class="${l.intact ? '' : 'bad'}"><td class="n">${l.id}</td><td>${when(l.at)}</td><td>${l.actor}</td><td>${EVENTS[l.event] ?? l.event}</td><td class="wide">${l.detail}</td></tr>`)}</tbody></table></div>
    ${isDemo && html`<p><button class="second" data-do="reset">Start the demo again</button></p>`}
  </section>`.text;
  return "Officers' desk";
}

const draft = (e, me, students) => html`
  ${e.ballot.map((p, n) => {
    const used = new Set(p.lines.map((l) => l.symbol));
    return html`<div class="draft-paper p${n % 5}"><h4>${p.title} <button class="link" data-do="remove-position" data-id="${p.id}">Remove</button></h4>
      <ul>${p.lines.map((l) => html`<li>${raw(symbol(l.symbol))} ${l.name} ${!l.none && html`<button class="link" data-do="remove-candidate" data-id="${l.id}" aria-label="Remove ${l.name}">Remove</button>`}</li>`)}</ul>
      <form class="inline" data-form="new-candidate" data-position="${p.id}">
        <label><span>Student ID</span><input name="code" list="students" inputmode="numeric" maxlength="9" required></label>
        <label><span>Symbol</span><select name="symbol" required><option value="">Choose</option>${state.symbols.filter((s) => !used.has(s.code)).map((s) => html`<option value="${s.code}">${s.name}</option>`)}</select></label>
        <label class="grow"><span>Pledge</span><input name="pledge" maxlength="160"></label>
        <button class="second">Add candidate</button><p class="problem" role="alert"></p></form></div>`;
  })}
  <datalist id="students">${students.filter((s) => s.checked).map((s) => html`<option value="${s.code}">${s.name}</option>`)}</datalist>
  <form class="inline" data-form="new-position" data-election="${e.id}">
    <label class="grow"><span>New position</span><input name="title" maxlength="80" required placeholder="Treasurer"></label>
    <button class="second">Add position</button><p class="problem" role="alert"></p></form>
  <p class="buttons">${me.chief ? html`<button class="main" data-do="publish" data-id="${e.id}">Publish</button>
    <button class="second" data-do="delete-election" data-id="${e.id}">Delete this draft</button>` : 'The chief officer publishes it.'}</p>`;

// What the buttons do ---------------------------------------------------------------

const signInAs = async (action, input) => {
  await post(action, input);
  await refresh();
};

const actions = {
  reload: async () => location.reload(),
  'sign-out': async () => { await post('sign-out'); await show(); },
  borrow: async ({ code }) => { await signInAs('sign-in', { code, password: 'voter123' }); await show(); },
  'borrow-officer': async ({ name, password }) => { await signInAs('officer-sign-in', { username: name, password }); await show(); },
  'be-officer': async () => { await signInAs('officer-sign-in', { username: 'officer', password: 'officer123' }); location.hash = '#/desk'; },
  check: async ({ id }) => { await post('check-student', { student: +id }); await show({ stay: true }); toast('Checked. This student can vote now.'); },
  publish: async ({ id }) => { await post('publish', { election: +id }); await show({ stay: true }); toast('Published. The ballot papers are final.'); },
  withdraw: async ({ id }) => { await post('withdraw', { election: +id }); await show({ stay: true }); toast('Withdrawn. It is a draft again.'); },
  'delete-election': async ({ id }) => { await post('delete-election', { election: +id }); await show({ stay: true }); toast('Draft deleted.'); },
  'remove-position': async ({ id }) => { await post('remove-position', { position: +id }); await show({ stay: true }); },
  'remove-candidate': async ({ id }) => { await post('remove-candidate', { candidate: +id }); await show({ stay: true }); },
  skip: async ({ id }) => { demo.skipTo(+id); if (location.hash === `#/results/${id}`) await show(); else location.hash = `#/results/${id}`; },
  reset: async () => { demo.reset(); if (['', '#/', '#'].includes(location.hash)) await show(); else location.hash = '#/'; toast('The demo is back at the start.'); },
  csv: async ({ id }) => {
    const { election, papers } = await get('results', { election: +id });
    const cell = (v) => `"${String(v ?? '').replace(/^([=+\-@])/, "'$1").replaceAll('"', '""')}"`;
    const lines = [['Position', 'Candidate', 'Department', 'Votes', 'Outcome'],
      ...papers.flatMap((p) => p.lines.map((l) => [p.title, l.name, l.dept, l.votes, l.outcome.toLowerCase()]))];
    const link = document.createElement('a');
    link.href = URL.createObjectURL(new Blob([`\ufeff${lines.map((l) => l.map(cell).join(',')).join('\r\n')}`], { type: 'text/csv' }));
    link.download = `${election.title.toLowerCase().replaceAll(/\W+/g, '-')}.csv`;
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 10_000);
  },
};

const forms = {
  'sign-in': async (data) => { await signInAs('sign-in', { code: data.code, password: data.password }); await show(); },
  'officer-sign-in': async (data) => { await signInAs('officer-sign-in', { username: data.username, password: data.password }); await show(); },
  register: async (data) => {
    await post('register', data);
    await signInAs('sign-in', { code: data.code, password: data.password });
    location.hash = '#/';
  },
  'new-election': async (data) => {
    const utc = (local) => (local ? new Date(local).toISOString() : '');
    const { id } = await post('new-election', { title: data.title, description: data.description, opens: utc(data.opens), closes: utc(data.closes) });
    await show({ stay: true });
    document.getElementById(`election-${id}`)?.scrollIntoView({ block: 'center' });
    toast('Draft saved. Now add positions and candidates.');
  },
  'new-position': async (data, form) => { await post('new-position', { election: +form.dataset.election, title: data.title }); await show({ stay: true }); },
  'new-candidate': async (data, form) => { await post('new-candidate', { position: +form.dataset.position, ...data }); await show({ stay: true }); },

  vote: async (data, form) => {
    const papers = [...form.querySelectorAll('.paper')];
    const empty = papers.filter((p) => !p.querySelector(':checked'));
    papers.forEach((p) => p.classList.toggle('missing', empty.includes(p)));
    if (empty.length) {
      empty[0].querySelector('input').focus();
      throw new Error(empty.length === 1 ? 'One paper has no stamp yet.' : `${empty.length} papers have no stamp yet.`);
    }
    await post('vote', { election: +form.dataset.election, choices: papers.map((p) => +p.querySelector(':checked').value) });
    const roomEl = form.closest('.room');
    if (!still.matches && boxFor?.isConnected && roomEl.classList.contains('live')) {
      const stage = roomEl.getBoundingClientRect();
      roomEl.querySelector('.box-spot').scrollIntoView({ block: 'nearest', behavior: 'smooth' });
      await new Promise((done) => setTimeout(done, stage.height > innerHeight ? 450 : 60));
      const drops = [];
      await foldAndDrop(papers, () => {
        const now = roomEl.getBoundingClientRect(), s = box.slot();
        return { x: now.left + s.x, y: now.top + s.y };
      }, () => drops.push(box.drop(1)));
      await Promise.all(drops);
      await new Promise((done) => setTimeout(done, 350));
    }
    await show();
  },
};

view.addEventListener('click', onClick);
document.querySelector('#who').addEventListener('click', onClick);
async function onClick(event) {
  const button = event.target.closest('[data-do]');
  if (!button) return;
  if (button.dataset.do === 'try') return tryIt(button);
  button.disabled = true;
  try {
    await actions[button.dataset.do](button.dataset);
  } catch (problem) {
    if (problem.status === 401) await show();
    toast(problem.message);
  } finally {
    button.disabled = false;
  }
}

view.addEventListener('submit', async (event) => {
  event.preventDefault();
  const form = event.target, button = form.querySelector('button:not([type="button"])'), problem = form.querySelector('.problem');
  problem.textContent = '';
  button.disabled = true;
  try {
    await forms[form.dataset.form](Object.fromEntries(new FormData(form)), form);
  } catch (error) {
    problem.textContent = error.message;
  } finally {
    button.disabled = false;
  }
});

view.addEventListener('change', (event) => {
  const paperEl = event.target.closest('.paper');
  if (!paperEl) return;
  paperEl.classList.remove('missing');
  paperEl.closest('form').querySelector('.problem').textContent = '';
});

// Pages -----------------------------------------------------------------------------

const pages = { '': votePage, register: registerPage, results: resultsPage, cheat: cheatPage, database: databasePage, desk: deskPage };
const TAB = { '': 'vote', register: 'vote' };

async function show({ stay = false } = {}) {
  const [name = '', id] = location.hash.replace(/^#\/?/, '').split('/');
  const page = pages[name] ? name : '';
  const top = scrollY;
  try {
    await refresh();
    const title = await pages[page](id);
    document.title = `${title} | BallotGuard`;
  } catch (problem) {
    view.innerHTML = html`<section class="page narrow"><h1>That didn't work</h1><p>${problem.message}</p><p><button class="main" data-do="reload">Try again</button></p></section>`.text;
  }
  for (const link of document.querySelectorAll('.top nav a')) {
    if (link.dataset.page === (TAB[page] ?? page)) link.setAttribute('aria-current', 'page');
    else link.removeAttribute('aria-current');
  }
  scrollTo(0, stay ? top : 0);
}

document.querySelector('#about').textContent = isDemo
  ? 'A demo with invented students. Votes stay in your browser; GitHub Pages can’t run MySQL.'
  : 'A database systems project. The rules of the election live in MySQL.';
addEventListener('hashchange', async () => { await show(); view.focus({ preventScroll: true }); });
await show();
