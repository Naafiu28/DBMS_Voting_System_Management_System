// Runs SQL through the mysql command-line client, the way a person would.
//
//   DB_CLIENT      how to start it as root, for example: mysql -uroot -proot
//   DB_CLIENT_APP  the same for the website's account
import { spawn } from 'node:child_process';

export const hasDatabase = Boolean(process.env.DB_CLIENT);

export function run(text, { as = 'root', database = 'voting_db' } = {}) {
  const client = as === 'root' ? process.env.DB_CLIENT : process.env.DB_CLIENT_APP;
  return new Promise((resolve, reject) => {
    const child = spawn('sh', ['-c', `${client} --default-character-set=utf8mb4 --batch --raw ${database}`]);
    let out = '', err = '';
    child.stdout.on('data', (data) => { out += data; });
    child.stderr.on('data', (data) => { err += data; });
    child.on('error', reject);
    child.on('close', () => {
      const failed = err.match(/ERROR (\d+) \((\w+)\)(?: at line \d+(?: in file: '[^']*')?)?: ([\s\S]*?)\s*$/);
      const [head, ...lines] = out.trimEnd().split('\n').map((line) => line.split('\t'));
      resolve({
        rows: lines.map((cells) => Object.fromEntries(head.map((name, i) => [name, cells[i]]))),
        error: failed && { code: Number(failed[1]), state: failed[2], message: failed[3] },
        raw: out + err,
      });
    });
    child.stdin.on('error', () => {}); // the client stops reading at the first error
    child.stdin.end(text);
  });
}

export async function ask(text, options) {
  const { rows, error, raw } = await run(text, options);
  if (error) throw new Error(raw);
  return rows;
}
