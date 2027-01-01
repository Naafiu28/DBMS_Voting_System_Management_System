// Where answers come from. On a PHP server: api.php and MySQL. On GitHub Pages:
// the copy of the rules in engine.js. The rest of the page can't tell them apart.

export const isDemo = document.documentElement.dataset.server === 'demo';

let engine = null;
if (isDemo) {
  const { createEngine } = await import('./engine.js');
  let storage = null;
  try {
    storage = window.localStorage;
  } catch {
    // Blocked storage: the demo still works until the tab closes.
  }
  engine = createEngine({ storage });
}

async function ask(method, action, input = {}) {
  let answer;
  try {
    answer = await fetch(`api.php?do=${action}${method === 'GET' ? `&${new URLSearchParams(input)}` : ''}`, {
      method,
      headers: method === 'POST' ? { 'content-type': 'application/json', 'x-ballotguard': '1' } : {},
      body: method === 'POST' ? JSON.stringify(input) : undefined,
    });
  } catch {
    throw new Error("The server didn't answer. Check your connection and try again.");
  }
  const body = await answer.json().catch(() => ({ error: "The server's answer made no sense. Look at the PHP error log." }));
  if (!answer.ok) throw Object.assign(new Error(body.error), { status: answer.status });
  return body;
}

export const get = engine ? engine.get : (action, input) => ask('GET', action, input);
export const post = engine ? engine.post : (action, input) => ask('POST', action, input);
export const demo = engine?.demo;
