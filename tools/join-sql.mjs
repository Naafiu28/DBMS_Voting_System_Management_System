// Joins the numbered files into sql/install.sql, the one file to import.
//   node tools/join-sql.mjs          writes it
//   node tools/join-sql.mjs --check  fails if it is out of date
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';

const folder = new URL('../sql/', import.meta.url);
const parts = readdirSync(folder).filter((name) => /^\d\d_.*\.sql$/.test(name)).sort();
const joined = `-- BallotGuard: the whole database in one file
--
--   mysql -u root -p < sql/install.sql
--   or in phpMyAdmin: Import, choose this file, Go
--
-- Made from the numbered files next to it by tools/join-sql.mjs. Change those.

${parts.map((name) => readFileSync(new URL(name, folder), 'utf8').trim()).join('\n\n\n')}
`;
const target = new URL('install.sql', folder);

if (process.argv.includes('--check')) {
  if (readFileSync(target, 'utf8') !== joined) {
    console.error('sql/install.sql is out of date. Run: node tools/join-sql.mjs');
    process.exit(1);
  }
} else {
  writeFileSync(target, joined);
  console.log(`sql/install.sql: ${parts.length} parts, ${joined.split('\n').length} lines`);
}
