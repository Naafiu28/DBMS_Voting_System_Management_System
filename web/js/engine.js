// The demo's stand-in for MySQL.
//
// GitHub Pages can't run a database, so this file follows the same rules as
// sql/04_rules.sql and sql/05_procedures.sql, and keeps its data in the visitor's
// browser. tests/contract.test.mjs sends the same requests to this file and to
// the real database, and fails if any answer differs.

import { sha256 } from './sha256.js';
import { DEPARTMENTS, SYMBOLS, OFFICERS, STUDENTS, NOT_CHECKED, LAST_YEAR, THIS_YEAR } from './demo-data.js';

const MINUTE = 60_000, HOUR = 60 * MINUTE, DAY = 24 * HOUR;
const VERSION = 1;
const NOTHING = '0'.repeat(64);

export class Refused extends Error {
  constructor(message, status = 409) {
    super(message);
    this.status = status;
  }
}
const refuse = (message, status) => { throw new Refused(message, status); };

function randomId() {
  return [...crypto.getRandomValues(new Uint8Array(16))].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function yearBefore(day) {
  const d = new Date(day);
  const same = new Date(Date.UTC(d.getUTCFullYear() - 1, d.getUTCMonth(), d.getUTCDate()));
  return same.getUTCMonth() === d.getUTCMonth() ? +same : Date.UTC(d.getUTCFullYear() - 1, d.getUTCMonth() + 1, 0);
}

const iso = (ms) => new Date(Math.floor(ms / 1000) * 1000).toISOString().replace('.000', '');

export function createEngine({ storage = null, key = 'ballotguard', clock = Date.now } = {}) {
  let db = load();
  const now = () => clock() + db.skipped;

  function load() {
    try {
      const saved = JSON.parse(storage?.getItem(key) ?? 'null');
      return saved?.version === VERSION ? saved : null;
    } catch {
      return null;
    }
  }

  function save() {
    try {
      storage?.setItem(key, JSON.stringify(db));
    } catch {
      // Private windows can refuse. The demo then lasts until the tab closes.
    }
  }

  function fresh() {
    const start = clock();
    const midnight = Math.floor(start / DAY) * DAY;
    db = {
      version: VERSION, skipped: 0, session: null, failures: [],
      students: STUDENTS.map(([code, name, dept], i) => ({
        id: i + 1, code, name, dept,
        email: `${name.toLowerCase().replaceAll(' ', '.')}@example.edu`,
        checked: NOT_CHECKED.includes(i + 1) ? null : start - (i < 60 ? 395 : 15) * DAY,
        password: secret('voter123', 'demo'),
      })),
      elections: [], positions: [], candidates: [], turnout: [], ballots: [], log: [],
    };

    const opened = yearBefore(midnight) + 4 * HOUR;
    addDemo(LAST_YEAR, opened, opened + 54 * HOUR, opened - 7 * DAY,
      STUDENTS.map((_, i) => i + 1).filter((id) => id <= 60 && id !== 6 && !LAST_YEAR.stayedHome.includes(id)));
    write('installer', 'LOG STARTED', 'The rules are switched on');
    const closes = midnight + 14 * DAY + 10 * HOUR;
    const title = addDemo(THIS_YEAR, midnight - 2 * DAY + 4 * HOUR, closes, start, THIS_YEAR.voted);
    write('admin', 'ELECTION DRAFTED', `2: ${title}`);
    write('admin', 'ELECTION PUBLISHED', `2: ${title}`);
    for (const id of THIS_YEAR.voted) write(db.students[id - 1].code, 'VOTED', 'Signed the register of election 2');
    return db;
  }

  function addDemo({ papers }, opens, closes, published, voted) {
    const id = db.elections.length + 1;
    const title = `Student council ${new Date(id === 1 ? opens + 2 * DAY : closes).getUTCFullYear()}`;
    db.elections.push({ id, title, description: 'The yearly vote for president, vice president and general secretary.', opens, closes, published });
    const put = (candidate, papersInBox) => {
      for (let n = 0; n < papersInBox; n++) db.ballots.push({ id: randomId(), candidate });
    };
    const add = (position, student, symbol, pledge, papersInBox) => {
      const candidate = db.candidates.length + 1;
      db.candidates.push({ id: candidate, position, student, symbol, pledge });
      put(candidate, papersInBox);
    };
    const first = db.positions.length + 1;
    papers.forEach(([name], i) => db.positions.push({ id: first + i, election: id, title: name, order: i + 1 }));
    if (id === 1) {
      papers.forEach(([, none, lines], i) => {
        add(first + i, null, 'none', '', none);
        for (const [symbol, student, pledge, count] of lines) add(first + i, student, symbol, pledge, count);
      });
    } else {
      papers.forEach(([, none], i) => add(first + i, null, 'none', '', none));
      papers.forEach(([, , lines], i) => {
        for (const [symbol, student, pledge, count] of lines) add(first + i, student, symbol, pledge, count);
      });
    }
    for (const student of voted) db.turnout.push({ election: id, student });
    db.ballots.sort((a, b) => (a.id < b.id ? -1 : 1));
    return title;
  }

  function secret(password, salt = randomId()) {
    return { salt, hash: sha256(`${salt}:${password}`) };
  }

  // The log ------------------------------------------------------------------

  const fingerprint = (e) => sha256([e.prev, e.id, iso(e.at), sha256(e.actor), sha256(e.event), sha256(e.detail)].join('/'));

  function write(actor, event, detail) {
    const last = db.log.at(-1);
    const entry = { id: (last?.id ?? 0) + 1, at: clock() + db.skipped, actor, event, detail, prev: last?.hash ?? NOTHING };
    entry.hash = fingerprint(entry);
    db.log.push(entry);
  }

  // Lookups ------------------------------------------------------------------

  const election = (id) => db.elections.find((e) => e.id === id);
  const position = (id) => db.positions.find((p) => p.id === id);
  const student = (id) => db.students.find((s) => s.id === id);
  const papersOf = (id) => db.positions.filter((p) => p.election === id).sort((a, b) => a.order - b.order);
  const linesOf = (id) => db.candidates.filter((c) => c.position === id)
    .sort((a, b) => (a.student === null) - (b.student === null) || a.id - b.id);
  const signed = (id) => db.turnout.filter((t) => t.election === id);
  const inBox = (candidate) => db.ballots.reduce((n, b) => n + (b.candidate === candidate), 0);

  function state(e) {
    if (!e.published) return 'DRAFT';
    if (now() < e.opens) return 'UPCOMING';
    return now() < e.closes ? 'OPEN' : 'CLOSED';
  }

  const showElection = (e) => ({
    id: e.id, title: e.title, description: e.description, opens: iso(e.opens), closes: iso(e.closes), state: state(e),
    papers: papersOf(e.id).length,
    voted: signed(e.id).length,
    can_vote: db.students.filter((s) => s.checked && s.checked < e.closes).length,
  });
  const showLine = (c) => ({
    id: c.id, symbol: c.symbol, name: c.student ? student(c.student).name : 'None of these',
    dept: c.student ? student(c.student).dept : null, pledge: c.pledge, none: c.student === null,
  });
  const showPapers = (id) => papersOf(id).map((p) => ({ id: p.id, title: p.title, lines: linesOf(p.id).map(showLine) }));
  const showDepartments = (e) => DEPARTMENTS.map(([code, name]) => {
    const able = db.students.filter((s) => s.dept === code && s.checked && s.checked < e.closes);
    const voted = new Set(signed(e.id).map((t) => t.student));
    return { code, name, can_vote: able.length, voted: able.filter((s) => voted.has(s.id)).length };
  }).sort((a, b) => (a.code < b.code ? -1 : 1));
  const newestFirst = (a, b) => b.opens - a.opens || b.id - a.id;

  function findElection(id, drafts = false) {
    const e = election(id);
    if (!e || (state(e) === 'DRAFT' && !drafts)) refuse('There is no such election', 404);
    return e;
  }

  function me() {
    if (db.session?.student) {
      const s = student(db.session.student);
      return {
        kind: 'student', code: s.code, name: s.name, checked: db.session.checked,
        voted: db.turnout.filter((t) => t.student === s.id).map((t) => t.election).sort((a, b) => a - b),
      };
    }
    if (db.session?.officer) {
      const [username, name, chief] = OFFICERS[db.session.officer - 1];
      return { kind: 'officer', username, name, chief };
    }
    return null;
  }

  // Input --------------------------------------------------------------------

  function text(input, name, max) {
    const value = input[name] ?? '';
    if (typeof value !== 'string') refuse(`"${name}" has to be text`, 400);
    if ([...value.trim()].length > max) refuse(`"${name}" can have ${max} characters at most`, 400);
    return value.trim();
  }
  function number(input, name) {
    const value = Number(input[name]);
    if (!Number.isInteger(value) || value < 1) refuse(`"${name}" has to be a number`, 400);
    return value;
  }
  function moment(input, name) {
    const value = text(input, name, 40);
    const ms = value === '' ? NaN : Date.parse(value);
    return Number.isNaN(ms) ? null : Math.floor(ms / 1000) * 1000;
  }
  const voter = () => db.session?.student ?? refuse('Sign in with your student ID first', 401);
  const officer = () => db.session?.officer ?? refuse('Sign in as an officer first', 401);
  const officerName = () => OFFICERS[officer() - 1][0];
  function chief() {
    if (!OFFICERS[officer() - 1][2]) refuse('Only the chief officer can do this');
  }

  function signIn(account, found, password) {
    db.failures = db.failures.filter((f) => f.at > now() - DAY);
    if (db.failures.filter((f) => f.account === account && f.at > now() - 15 * MINUTE).length >= 5) {
      refuse('Too many wrong passwords. Wait 15 minutes and try again');
    }
    if (!found || sha256(`${found.salt}:${password}`) !== found.hash) {
      db.failures.push({ account, at: now() });
      refuse("That ID and password don't match", 401);
    }
    db.failures = db.failures.filter((f) => f.account !== account);
  }

  // Rules --------------------------------------------------------------------

  const isDraft = (id) => Boolean(election(id)) && !election(id).published;
  const FINAL = 'The ballot papers are final once the election is published';

  function castBallot(studentId, electionId, choices) {
    const e = election(electionId);
    const status = e ? state(e) : 'DRAFT';
    if (status === 'DRAFT') refuse('There is no such election');
    if (status === 'UPCOMING') refuse('Voting has not started yet');
    if (status === 'CLOSED') refuse('Voting has ended');
    if (!student(studentId).checked) refuse('An officer has to check this student before they can vote');
    if (db.turnout.some((t) => t.election === electionId && t.student === studentId)) {
      refuse('You have already voted in this election');
    }
    const papers = papersOf(electionId);
    const marked = new Set(choices.map((id) => db.candidates.find((c) => c.id === id)?.position));
    if (choices.length !== papers.length || new Set(choices).size !== papers.length || !papers.every((p) => marked.has(p.id))) {
      refuse('Put exactly one mark on every paper');
    }
    db.turnout.push({ election: electionId, student: studentId });
    write(student(studentId).code, 'VOTED', `Signed the register of election ${electionId}`);
    for (const candidate of choices) db.ballots.push({ id: randomId(), candidate });
    db.ballots.sort((a, b) => (a.id < b.id ? -1 : 1));
  }

  const read = {
    hello: () => ({
      me: me(),
      elections: db.elections.filter((e) => state(e) !== 'DRAFT').sort(newestFirst).map(showElection),
      departments: DEPARTMENTS.map(([code, name]) => ({ code, name })),
      symbols: SYMBOLS.map(([code, name]) => ({ code, name })).sort((a, b) => (a.name < b.name ? -1 : 1)),
    }),

    papers: (input) => {
      const e = findElection(number(input, 'election'), Boolean(db.session?.officer));
      return { election: showElection(e), papers: showPapers(e.id) };
    },

    results: (input) => {
      const e = findElection(number(input, 'election'));
      if (state(e) !== 'CLOSED') refuse('The box stays shut until voting has ended');
      const papers = papersOf(e.id).map((p) => {
        const lines = linesOf(p.id).map((c) => ({ ...showLine(c), votes: inBox(c.id) }));
        const most = Math.max(...lines.map((l) => l.votes));
        const level = lines.filter((l) => l.votes === most).length;
        return {
          id: p.id, title: p.title, papers: lines.reduce((n, l) => n + l.votes, 0),
          lines: lines.map(({ pledge, ...line }) => ({
            ...line,
            outcome: line.votes < most || most === 0 ? '' : level > 1 ? 'TIED' : line.none ? 'NOBODY ELECTED' : 'ELECTED',
          })),
        };
      });
      return { election: showElection(e), papers, departments: showDepartments(e) };
    },

    desk: () => {
      officer();
      let prev = NOTHING;
      const intact = new Map(db.log.map((entry) => {
        const ok = entry.prev === prev && entry.hash === fingerprint(entry);
        prev = entry.hash;
        return [entry.id, ok];
      }));
      return {
        elections: [...db.elections].sort(newestFirst).map((e) => ({
          ...showElection(e),
          ballot: showPapers(e.id),
          box: papersOf(e.id).map((p) => ({
            title: p.title, signatures: signed(e.id).length, papers: linesOf(p.id).reduce((n, c) => n + inBox(c.id), 0),
          })),
          departments: showDepartments(e),
        })),
        students: [...db.students].sort((a, b) => (a.code < b.code ? -1 : 1))
          .map(({ id, code, name, email, dept, checked }) => ({ id, code, name, email, dept, checked: Boolean(checked) })),
        log: db.log.slice(-60).reverse()
          .map(({ id, at, actor, event, detail }) => ({ id, at: iso(at), actor, event, detail, intact: intact.get(id) })),
        check: {
          written: db.log.at(-1).id, found: db.log.length,
          broken: [...intact.values()].filter((ok) => !ok).length, end_matches: true, seal: db.log.at(-1).hash,
        },
      };
    },
  };

  const write_ = {
    'sign-in': (input) => {
      const code = text(input, 'code', 20);
      const found = db.students.find((s) => s.code === code);
      signIn(`student ${code}`, found?.password, text(input, 'password', 200));
      db.session = { student: found.id, checked: Boolean(found.checked) };
      return { me: me() };
    },
    'officer-sign-in': (input) => {
      const name = text(input, 'username', 40).toLowerCase();
      const at = OFFICERS.findIndex(([username]) => username === name);
      signIn(`officer ${name}`, at < 0 ? null : secret(OFFICERS[at][3], 'demo'), text(input, 'password', 200));
      db.session = { officer: at + 1 };
      return { me: me() };
    },
    'sign-out': () => {
      db.session = null;
      return { me: null };
    },

    register: (input) => {
      const password = input.password ?? '';
      if (typeof password !== 'string' || [...password].length < 8) refuse('The password needs at least 8 characters');
      if (new TextEncoder().encode(password).length > 72) refuse('The password can have 72 characters at most');
      const code = text(input, 'code', 20), name = text(input, 'name', 80);
      const email = text(input, 'email', 120).toLowerCase(), dept = text(input, 'dept', 8);
      if (!/^[0-9]{9}$/.test(code)) refuse('A student ID has 9 digits');
      if ([...name].length < 3) refuse('Write your full name');
      if (!/^.+@.+\..+$/.test(email)) refuse('Write your email address, like name@example.edu');
      if (!DEPARTMENTS.some(([d]) => d === dept)) refuse('Choose your department');
      if (db.students.some((s) => s.code === code)) refuse('This student ID is already registered');
      if (db.students.some((s) => s.email === email)) refuse('This email address is already registered');
      db.students.push({ id: db.students.length + 1, code, name, email, dept, checked: null, password: secret(password) });
      write(code, 'REGISTERED', 'Waiting for an officer');
      return { registered: code };
    },

    vote: (input) => {
      const { choices } = input;
      if (!Array.isArray(choices) || choices.some((id) => !Number.isInteger(id))) refuse('Put exactly one mark on every paper');
      castBallot(voter(), number(input, 'election'), choices);
      return { me: me() };
    },

    'check-student': (input) => {
      const who = officerName();
      const s = student(number(input, 'student')) ?? refuse('There is no such student');
      if (!s.checked) {
        s.checked = now();
        write(who, 'STUDENT CHECKED', s.code);
      }
      return { done: true };
    },

    'new-election': (input) => {
      const who = officerName();
      const title = text(input, 'title', 120), description = text(input, 'description', 400);
      const opens = moment(input, 'opens'), closes = moment(input, 'closes');
      if (title.length < 3) refuse('Give the election a name');
      if (opens === null || closes === null || closes <= opens) refuse('The closing time has to be after the opening time');
      if (db.elections.some((e) => e.title.toLowerCase() === title.toLowerCase())) refuse('There is already an election with this name');
      const id = Math.max(0, ...db.elections.map((e) => e.id), db.lastElection ?? 0) + 1;
      db.lastElection = id;
      db.elections.push({ id, title, description, opens, closes, published: null });
      write(who, 'ELECTION DRAFTED', `${id}: ${title}`);
      return { id };
    },
    'new-position': (input) => {
      officer();
      const electionId = number(input, 'election'), title = text(input, 'title', 80);
      if (title.length < 3) refuse('Give the position a name');
      const papers = papersOf(electionId);
      if (papers.some((p) => p.title.toLowerCase() === title.toLowerCase())) refuse('This election already has that position');
      if (!isDraft(electionId)) refuse(FINAL);
      const id = Math.max(db.lastPosition ?? 0, ...db.positions.map((p) => p.id)) + 1;
      db.lastPosition = id;
      db.positions.push({ id, election: electionId, title, order: Math.max(0, ...papers.map((p) => p.order)) + 1 });
      addCandidate(id, null, 'none', '');
      return { id };
    },
    'new-candidate': (input) => {
      officer();
      const positionId = number(input, 'position');
      const s = db.students.find((one) => one.code === text(input, 'code', 20));
      const symbol = text(input, 'symbol', 16), pledge = text(input, 'pledge', 160);
      if (!s) refuse('No student has this ID');
      if (!SYMBOLS.some(([code]) => code === symbol)) refuse('Choose a symbol for the candidate');
      if (db.candidates.some((c) => c.position === positionId && c.symbol === symbol)) {
        refuse('Another candidate on this paper has that symbol');
      }
      const electionId = position(positionId)?.election;
      if (!isDraft(electionId)) refuse(FINAL);
      if (!s.checked) refuse('An officer has to check this student before they can stand');
      if (db.candidates.some((c) => c.student === s.id && position(c.position).election === electionId)) {
        refuse('This student already stands in this election');
      }
      return { id: addCandidate(positionId, s.id, symbol, pledge) };
    },
    'remove-position': (input) => {
      officer();
      const p = position(number(input, 'position'));
      if (p) {
        if (!isDraft(p.election)) refuse(FINAL);
        db.positions = db.positions.filter((other) => other !== p);
        db.candidates = db.candidates.filter((c) => c.position !== p.id);
      }
      return { done: true };
    },
    'remove-candidate': (input) => {
      officer();
      const c = db.candidates.find((one) => one.id === number(input, 'candidate'));
      if (c) {
        if (!isDraft(position(c.position).election)) refuse(FINAL);
        if (c.student === null) refuse('Every ballot paper keeps its "None of these" line');
        db.candidates = db.candidates.filter((other) => other !== c);
      }
      return { done: true };
    },

    publish: (input) => {
      officer();
      const id = number(input, 'election');
      chief();
      if (!isDraft(id)) refuse('This election is not a draft');
      const e = election(id);
      if (e.closes <= now()) refuse('The closing time has already passed');
      const papers = papersOf(id);
      if (!papers.length) refuse('Add a position before you publish');
      if (papers.some((p) => !linesOf(p.id).some((c) => c.student))) refuse('Every position needs at least one candidate');
      e.published = now();
      write(officerName(), 'ELECTION PUBLISHED', `${id}: ${e.title}`);
      return { done: true };
    },
    withdraw: (input) => {
      officer();
      const e = election(number(input, 'election'));
      chief();
      if (e && !e.published) refuse('This election is still a draft');
      if (e) {
        if (state(e) !== 'UPCOMING') refuse('This election has started, so nothing about it can change');
        e.published = null;
        write(officerName(), 'ELECTION WITHDRAWN', `${e.id}: ${e.title}`);
      }
      return { done: true };
    },
    'delete-election': (input) => {
      officer();
      const e = election(number(input, 'election'));
      chief();
      if (e) {
        if (e.published) refuse('Only a draft can be deleted');
        const gone = papersOf(e.id).map((p) => p.id);
        db.elections = db.elections.filter((other) => other !== e);
        db.positions = db.positions.filter((p) => !gone.includes(p.id));
        db.candidates = db.candidates.filter((c) => !gone.includes(c.position));
        write(officerName(), 'DRAFT DELETED', `${e.id}: ${e.title}`);
      }
      return { done: true };
    },
  };

  function addCandidate(positionId, studentId, symbol, pledge) {
    const id = Math.max(db.lastCandidate ?? 0, ...db.candidates.map((c) => c.id)) + 1;
    db.lastCandidate = id;
    db.candidates.push({ id, position: positionId, student: studentId, symbol, pledge });
    return id;
  }

  if (!db) fresh();

  return {
    async get(action, input = {}) {
      return structuredClone((read[action] ?? (() => refuse('There is nothing here', 404)))(input));
    },
    async post(action, input = {}) {
      try {
        return structuredClone((write_[action] ?? (() => refuse('There is nothing here', 404)))(input));
      } finally {
        save();
      }
    },

    // Only the demo has these --------------------------------------------------
    demo: {
      skipTo(id) {
        db.skipped += Math.max(0, election(id).closes - now() + 1000);
        save();
      },
      reset() {
        fresh();
        save();
      },
      tables(electionId) {
        const mine = new Set(papersOf(electionId).flatMap((p) => linesOf(p.id).map((c) => c.id)));
        return {
          turnout: signed(electionId).map((t) => ({ election_id: t.election, student: student(t.student).code })),
          ballots: db.ballots.filter((b) => mine.has(b.candidate)).map((b) => ({ ballot_id: b.id, candidate_id: b.candidate })),
        };
      },
    },
  };
}
