// TypeScript test file for scripts/rules/javascript.yml.
// Run: semgrep --test --config scripts/rules --metrics=off --disable-version-check tests/rules
// One unsafe ("ruleid") and one safe ("ok") example per rule. Unsafe on purpose.
import * as cp from "node:child_process";
import { execFile } from "child_process";
import type { Request } from "express";

// ---- kss-js-eval (CWE-95)
export function evalTs(req: Request): unknown {
  // ruleid: kss-js-eval
  const bad = eval(String(req.query.expr));
  // ok: kss-js-eval
  const good = JSON.parse(String(req.query.expr));
  return [bad, good];
}

// ---- kss-js-function-constructor (CWE-95)
export function functionTs(req: Request): void {
  // ruleid: kss-js-function-constructor
  const bad = new Function(String(req.body.code));
  // ok: kss-js-function-constructor
  const good = new Function("a", "b", "return a + b");
  void [bad, good];
}

// ---- kss-js-child-process-dynamic-command (CWE-78)
export function childProcessTs(req: Request): void {
  // ruleid: kss-js-child-process-dynamic-command
  cp.execSync(`ls ${req.query.dir}`);
  // ok: kss-js-child-process-dynamic-command
  execFile("ls", ["-l", String(req.query.dir)], () => {});
}

// ---- kss-js-sql-built-from-text (CWE-89)
export function sqlTs(db: any, id: string): void {
  // ruleid: kss-js-sql-built-from-text
  db.query(`SELECT * FROM users WHERE id = ${id}`);
  // ok: kss-js-sql-built-from-text
  db.query("SELECT * FROM users WHERE id = $1", [id]);
}

// Taint mode: the text is built in a variable and used later in the same function.
export function sqlVariableTs(db: any, cache: any, http: any, id: string, term: string): void {
  // Unsafe
  const q1 = `SELECT * FROM users WHERE id = ${id}`;
  // ruleid: kss-js-sql-built-from-text
  db.query(q1);

  let q2 = "SELECT * FROM users WHERE 1=1";
  q2 += " AND name = '" + term + "'";
  // ruleid: kss-js-sql-built-from-text
  db.query(q2);

  const q3 = "DELETE FROM users WHERE id = ".concat(id);
  // ruleid: kss-js-sql-built-from-text
  db.execute(q3);

  const q4 = `SELECT * FROM users WHERE id = ${id}`;
  // ruleid: kss-js-sql-built-from-text
  db.query({ text: q4 });

  const q5 = `
    SELECT id, name
    FROM users
    WHERE name = '${term}'
    ORDER BY id
  `;
  // ruleid: kss-js-sql-built-from-text
  db.query(q5);

  // Safe
  const s1 = "SELECT * FROM users WHERE id = $1 AND name = $2";
  // ok: kss-js-sql-built-from-text
  db.query(s1, [id, term]);

  const s2 = "SELECT * FROM " + "users WHERE id = ?";
  // ok: kss-js-sql-built-from-text
  db.query(s2, [id]);

  let s3 = "SELECT * FROM users WHERE 1=1";
  s3 += " AND active = 1";
  // ok: kss-js-sql-built-from-text
  db.query(s3);

  const like = `%${term}%`;
  // ok: kss-js-sql-built-from-text
  db.query("SELECT * FROM users WHERE name LIKE ?", [like]);

  const key = `select-from-${id}`;
  // ok: kss-js-sql-built-from-text
  cache.get(key);

  const url = `/api/update/${id}/set`;
  // ok: kss-js-sql-built-from-text
  http.get(url);
}

export class UserRepo {
  constructor(private db: any) {}

  findByName(name: string): unknown {
    const sql = `SELECT * FROM users WHERE name = '${name}'`;
    // ruleid: kss-js-sql-built-from-text
    return this.db.query(sql);
  }
}

// ---- kss-js-innerhtml-dynamic (CWE-79)
export function innerHtmlTs(el: HTMLElement, name: string): void {
  // ruleid: kss-js-innerhtml-dynamic
  el.innerHTML = `<b>${name}</b>`;
  // ok: kss-js-innerhtml-dynamic
  el.textContent = name;
}

// ---- kss-js-document-write-dynamic (CWE-79)
export function documentWriteTs(name: string): void {
  // ruleid: kss-js-document-write-dynamic
  document.write("<p>" + name + "</p>");
  // ok: kss-js-document-write-dynamic
  document.write("<p>fixed</p>");
}

// ---- kss-js-tls-verification-disabled (CWE-295)
export function tlsTs(https: any): void {
  // ruleid: kss-js-tls-verification-disabled
  https.get("https://example.com", { rejectUnauthorized: false });
  // ok: kss-js-tls-verification-disabled
  https.get("https://example.com", { rejectUnauthorized: true });
}

// SQL split into pieces, and reassigned with q = q + ...
function sqlPieces(db, n) {
  const split = "SELECT * " + "FROM users WHERE id = " + n;
  // ruleid: kss-js-sql-built-from-text
  db.query(split);
  let again = "SELECT * FROM users";
  again = again + " WHERE a = " + n;
  // ruleid: kss-js-sql-built-from-text
  db.query(again);
  const fixed = "SELECT id " + "FROM users " + "WHERE id = ?";
  // ok: kss-js-sql-built-from-text
  db.query(fixed, [n]);
}
