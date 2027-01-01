// The demo page must not promise something the real system doesn't do.
// Every step goes to the JavaScript copy and, if API_URL is set, through PHP to
// the real database. Both have to answer the same.
import { test, describe } from 'node:test';
import assert from 'node:assert/strict';
import { createEngine } from '../web/js/engine.js';

const url = process.env.API_URL;
const DAY = 86_400_000;
const at = (days) => new Date(Math.floor(Date.now() / DAY) * DAY + days * DAY).toISOString();

const demo = (() => {
  const engine = createEngine();
  return async (method, action, input) => {
    try {
      return { status: 200, body: await engine[method](action, input) };
    } catch (problem) {
      if (!problem.status) throw problem;
      return { status: problem.status, body: { error: problem.message } };
    }
  };
})();

const real = (() => {
  let cookie = '';
  return async (method, action, input = {}) => {
    const query = method === 'get' ? `&${new URLSearchParams(input)}` : '';
    const answer = await fetch(`${url}?do=${action}${query}`, {
      method: method.toUpperCase(),
      headers: { cookie, 'x-ballotguard': '1', 'content-type': 'application/json' },
      body: method === 'post' ? JSON.stringify(input) : undefined,
    });
    for (const line of answer.headers.getSetCookie()) cookie = line.split(';')[0];
    return { status: answer.status, body: await answer.json() };
  };
})();

// Times of day and fingerprints differ between two runs. Nothing else may.
const plain = (value) => JSON.parse(JSON.stringify(value, (key, inner) => {
  if (key === 'seal') return /^[0-9a-f]{64}$/.test(inner) ? 'a fingerprint' : inner;
  if (key === 'at') return /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(inner) ? 'a time' : inner;
  return inner;
}));

const get = (action, input) => ({ method: 'get', action, input });
const post = (action, input) => ({ method: 'post', action, input });
const no = (step, error) => ({ ...step, error });

const steps = [
  get('hello'),
  get('papers', { election: 2 }),
  get('papers', { election: 1 }),
  get('results', { election: 1 }),
  no(get('results', { election: 2 }), 'The box stays shut until voting has ended'),
  no(get('papers', { election: 99 }), 'There is no such election'),
  no(get('papers', {}), '"election" has to be a number'),
  no(get('desk'), 'Sign in as an officer first'),
  no(get('nothing'), 'There is nothing here'),

  // A student votes
  no(post('vote', { election: 2, choices: [13, 16, 18] }), 'Sign in with your student ID first'),
  no(post('sign-in', { code: '011221005', password: 'wrong' }), "That ID and password don't match"),
  no(post('sign-in', { code: '999999999', password: 'voter123' }), "That ID and password don't match"),
  post('sign-in', { code: '011221005', password: 'voter123' }),
  get('hello'),
  no(post('vote', { election: 2, choices: [13, 16] }), 'Put exactly one mark on every paper'),
  no(post('vote', { election: 2, choices: [13, 13, 18] }), 'Put exactly one mark on every paper'),
  no(post('vote', { election: 2, choices: [13, 14, 18] }), 'Put exactly one mark on every paper'),
  no(post('vote', { election: 2, choices: [2, 5, 8] }), 'Put exactly one mark on every paper'),
  no(post('vote', { election: 2, choices: ['13', '16', '18'] }), 'Put exactly one mark on every paper'),
  no(post('vote', { election: 2, choices: '[13,16,18]' }), 'Put exactly one mark on every paper'),
  no(post('vote', { election: 1, choices: [2, 5, 8] }), 'Voting has ended'),
  no(post('vote', { election: 99, choices: [2, 5, 8] }), 'There is no such election'),
  post('vote', { election: 2, choices: [18, 13, 11] }),
  no(post('vote', { election: 2, choices: [13, 16, 18] }), 'You have already voted in this election'),
  no(get('desk'), 'Sign in as an officer first'),
  no(post('check-student', { student: 6 }), 'Sign in as an officer first'),
  post('sign-out'),
  get('hello'),

  // A student nobody has checked
  post('sign-in', { code: '011221006', password: 'voter123' }),
  no(post('vote', { election: 2, choices: [13, 16, 18] }), 'An officer has to check this student before they can vote'),
  post('sign-out'),

  // A new student
  no(post('register', { code: '12', name: 'Mou Ahsan', email: 'mou@example.edu', dept: 'CSE', password: 'long enough' }), 'A student ID has 9 digits'),
  no(post('register', { code: '011231001', name: 'Mou Ahsan', email: 'mou', dept: 'CSE', password: 'long enough' }), 'Write your email address, like name@example.edu'),
  no(post('register', { code: '011231001', name: 'Mou Ahsan', email: 'mou@example.edu', dept: 'XX', password: 'long enough' }), 'Choose your department'),
  no(post('register', { code: '011231001', name: 'Mou Ahsan', email: 'mou@example.edu', dept: 'CSE', password: 'short' }), 'The password needs at least 8 characters'),
  no(post('register', { code: '011221001', name: 'Mou Ahsan', email: 'mou@example.edu', dept: 'CSE', password: 'long enough' }), 'This student ID is already registered'),
  no(post('register', { code: '011231001', name: 'Mou Ahsan', email: 'Sadia.Islam@example.edu', dept: 'CSE', password: 'long enough' }), 'This email address is already registered'),
  no(post('register', { code: '011231001', name: 'x'.repeat(81), email: 'mou@example.edu', dept: 'CSE', password: 'long enough' }), '"name" can have 80 characters at most'),
  post('register', { code: '011231001', name: ' মৌ আহসান ', email: 'Mou@Example.edu', dept: 'CSE', password: 'long enough' }),
  post('sign-in', { code: '011231001', password: 'long enough' }),
  no(post('vote', { election: 2, choices: [13, 16, 18] }), 'An officer has to check this student before they can vote'),
  post('sign-out'),

  // The officers
  no(post('officer-sign-in', { username: 'admin', password: 'nope' }), "That ID and password don't match"),
  post('officer-sign-in', { username: 'officer', password: 'officer123' }),
  get('desk'),
  post('check-student', { student: 73 }),
  post('check-student', { student: 73 }),
  no(post('check-student', { student: 999 }), 'There is no such student'),
  no(post('new-election', { title: 'X', description: '', opens: at(20), closes: at(21) }), 'Give the election a name'),
  no(post('new-election', { title: 'Class monitor', description: '', opens: at(21), closes: at(20) }), 'The closing time has to be after the opening time'),
  no(post('new-election', { title: 'Class monitor', description: '', opens: 'soon', closes: at(20) }), 'The closing time has to be after the opening time'),
  post('new-election', { title: 'Class monitor', description: 'For section B', opens: at(20), closes: at(21) }),
  no(post('new-election', { title: 'class MONITOR', description: '', opens: at(20), closes: at(21) }), 'There is already an election with this name'),
  no(get('results', { election: 3 }), 'There is no such election'),
  post('new-position', { election: 3, title: 'Monitor' }),
  no(post('new-position', { election: 3, title: 'monitor' }), 'This election already has that position'),
  no(post('new-position', { election: 2, title: 'Treasurer' }), 'The ballot papers are final once the election is published'),
  no(post('publish', { election: 3 }), 'Only the chief officer can do this'),
  no(post('new-candidate', { position: 7, code: '000000000', symbol: 'cup', pledge: '' }), 'No student has this ID'),
  no(post('new-candidate', { position: 7, code: '011221020', symbol: 'none', pledge: '' }), 'Choose a symbol for the candidate'),
  no(post('new-candidate', { position: 7, code: '011221006', symbol: 'cup', pledge: '' }), 'An officer has to check this student before they can stand'),
  post('new-candidate', { position: 7, code: '011221020', symbol: 'cup', pledge: 'Quiet mornings.' }),
  no(post('new-candidate', { position: 7, code: '011221022', symbol: 'cup', pledge: '' }), 'Another candidate on this paper has that symbol'),
  no(post('new-candidate', { position: 7, code: '011221020', symbol: 'key', pledge: '' }), 'This student already stands in this election'),
  no(post('new-candidate', { position: 4, code: '011221020', symbol: 'cup', pledge: '' }), 'The ballot papers are final once the election is published'),
  post('new-candidate', { position: 7, code: '011231001', symbol: 'bulb', pledge: '' }),
  no(post('remove-candidate', { candidate: 20 }), 'Every ballot paper keeps its "None of these" line'),
  no(post('remove-candidate', { candidate: 13 }), 'The ballot papers are final once the election is published'),
  post('remove-candidate', { candidate: 22 }),
  get('papers', { election: 3 }),
  get('desk'),
  post('sign-out'),

  // The chief
  post('officer-sign-in', { username: 'admin', password: 'admin123' }),
  post('publish', { election: 3 }),
  no(post('publish', { election: 3 }), 'This election is not a draft'),
  no(post('remove-position', { position: 7 }), 'The ballot papers are final once the election is published'),
  no(post('delete-election', { election: 3 }), 'Only a draft can be deleted'),
  get('hello'),
  post('sign-out'),
  get('papers', { election: 3 }),
  post('sign-in', { code: '011221010', password: 'voter123' }),
  no(post('vote', { election: 3, choices: [21] }), 'Voting has not started yet'),
  post('sign-out'),
  post('officer-sign-in', { username: 'admin', password: 'admin123' }),
  no(post('withdraw', { election: 2 }), 'This election has started, so nothing about it can change'),
  post('withdraw', { election: 3 }),
  no(post('withdraw', { election: 3 }), 'This election is still a draft'),
  post('remove-candidate', { candidate: 21 }),
  no(post('publish', { election: 3 }), 'Every position needs at least one candidate'),
  post('remove-position', { position: 7 }),
  no(post('publish', { election: 3 }), 'Add a position before you publish'),
  post('new-election', { title: 'Yesterday', description: '', opens: at(-3), closes: at(-2) }),
  no(post('publish', { election: 4 }), 'The closing time has already passed'),
  post('delete-election', { election: 4 }),
  post('delete-election', { election: 3 }),
  post('sign-out'),

  // An election that opens the moment it is published
  post('officer-sign-in', { username: 'admin', password: 'admin123' }),
  post('new-election', { title: 'Cricket captain', description: '', opens: at(-1), closes: at(3) }),
  post('new-position', { election: 5, title: 'Captain' }),
  post('new-candidate', { position: 8, code: '011221023', symbol: 'bell', pledge: '' }),
  post('publish', { election: 5 }),
  no(post('withdraw', { election: 5 }), 'This election has started, so nothing about it can change'),
  get('desk'),
  post('sign-out'),
  post('sign-in', { code: '011221010', password: 'voter123' }),
  post('vote', { election: 5, choices: [23] }),
  post('sign-out'),
  get('hello'),

  // Guessing passwords
  ...Array(5).fill(no(post('sign-in', { code: '011221001', password: 'guess' }), "That ID and password don't match")),
  no(post('sign-in', { code: '011221001', password: 'voter123' }), 'Too many wrong passwords. Wait 15 minutes and try again'),
  post('sign-in', { code: '011221002', password: 'voter123' }),
];

describe(`the demo ${url ? 'and the real server agree' : 'answers as promised'}`, { concurrency: false }, () => {
  steps.forEach(({ method, action, input, error }, i) => {
    test(`${i + 1}. ${action} ${input ? JSON.stringify(input).slice(0, 90) : ''}`, async () => {
      const fromDemo = await demo(method, action, input);
      assert.equal(fromDemo.body.error, error);
      assert.equal(fromDemo.status === 200, !error);
      if (url) assert.deepEqual(plain(await real(method, action, input)), plain(fromDemo));
    });
  });
});
