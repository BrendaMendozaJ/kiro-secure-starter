// Test file for scripts/rules/javascript.yml.
// Run: semgrep --test --config scripts/rules --metrics=off --disable-version-check tests/rules
// "ruleid" = the rule must report the next line. "ok" = it must not.
// This file is unsafe on purpose. The kit's own checks skip tests/rules. Do not copy it to a project.
const child_process = require("child_process");
const cp = require("node:child_process");
const { exec, execFile, spawn } = require("child_process");
const express = require("express");
const app = express();

// ---- kss-js-eval (CWE-95)
function evalTests(req) {
  // ruleid: kss-js-eval
  eval(req.query.expr);
  // ruleid: kss-js-eval
  eval("1 + " + req.query.n);
  // ok: kss-js-eval
  eval("1 + 1");
  // ok: kss-js-eval
  JSON.parse(req.query.expr);
}

// ---- kss-js-function-constructor (CWE-95)
function functionTests(req) {
  // ruleid: kss-js-function-constructor
  const f = new Function("a", req.body.code);
  // ruleid: kss-js-function-constructor
  const g = Function(req.body.code);
  // ok: kss-js-function-constructor
  const h = new Function("a", "b", "return a + b");
}

// ---- kss-js-child-process-dynamic-command (CWE-78)
function childProcessTests(req) {
  // ruleid: kss-js-child-process-dynamic-command
  child_process.exec("ls " + req.query.dir);
  // ruleid: kss-js-child-process-dynamic-command
  cp.execSync(`ping -c 1 ${req.query.host}`);
  // ruleid: kss-js-child-process-dynamic-command
  exec(req.query.cmd, () => {});
  // ruleid: kss-js-child-process-dynamic-command
  spawn(req.query.cmd, [], { shell: true });
  // ok: kss-js-child-process-dynamic-command
  child_process.exec("ls -l");
  // ok: kss-js-child-process-dynamic-command
  execFile("ls", ["-l", req.query.dir], () => {});
  // ok: kss-js-child-process-dynamic-command
  spawn("ping", ["-c", "1", req.query.host]);
  // ok: kss-js-child-process-dynamic-command
  /a(b)/.exec(req.query.text);
}

// ---- kss-js-sql-built-from-text (CWE-89)
function sqlTests(db, req) {
  // ruleid: kss-js-sql-built-from-text
  db.query(`SELECT * FROM users WHERE name = '${req.query.name}'`);
  // ruleid: kss-js-sql-built-from-text
  db.query("SELECT * FROM users WHERE id = " + req.params.id);
  // ruleid: kss-js-sql-built-from-text
  db.execute("DELETE FROM users WHERE id = ".concat(req.params.id));
  // ok: kss-js-sql-built-from-text
  db.query("SELECT * FROM users WHERE name = $1", [req.query.name]);
  // ok: kss-js-sql-built-from-text
  db.query(`SELECT * FROM users WHERE name = ?`, [req.query.name]);
  // ok: kss-js-sql-built-from-text
  db.get("SELECT * FROM users WHERE id = ?", req.params.id);
  // ok: kss-js-sql-built-from-text
  logger.query(`user ${req.params.id} asked for help`);
}

// Taint mode: the text is built in a variable and used later in the same function.
function sqlVariableTests(db, req, cache, http) {
  // Unsafe
  const q1 = `SELECT * FROM users WHERE id = ${req.params.id}`;
  // ruleid: kss-js-sql-built-from-text
  db.query(q1);

  let q2 = "SELECT * FROM users WHERE 1=1";
  q2 += " AND name = '" + req.query.name + "'";
  // ruleid: kss-js-sql-built-from-text
  db.query(q2);

  const q3 = "DELETE FROM users WHERE id = ".concat(req.params.id);
  // ruleid: kss-js-sql-built-from-text
  db.execute(q3);

  const q4 = `SELECT * FROM users WHERE id = ${req.params.id}`;
  // ruleid: kss-js-sql-built-from-text
  db.query({ text: q4 });

  const q5 = `
    SELECT id, name
    FROM users
    WHERE name = '${req.query.name}'
    ORDER BY id
  `;
  // ruleid: kss-js-sql-built-from-text
  db.query(q5);

  // Safe
  const s1 = "SELECT * FROM users WHERE id = $1 AND name = $2";
  // ok: kss-js-sql-built-from-text
  db.query(s1, [req.params.id, req.query.name]);

  const s2 = "SELECT * FROM " + "users WHERE id = ?";
  // ok: kss-js-sql-built-from-text
  db.query(s2, [req.params.id]);

  let s3 = "SELECT * FROM users WHERE 1=1";
  s3 += " AND active = 1";
  // ok: kss-js-sql-built-from-text
  db.query(s3);

  const like = `%${req.query.term}%`;
  // ok: kss-js-sql-built-from-text
  db.query("SELECT * FROM users WHERE name LIKE ?", [like]);

  const key = `select-from-${req.params.id}`;
  // ok: kss-js-sql-built-from-text
  cache.get(key);

  const url = `/api/update/${req.params.id}/set`;
  // ok: kss-js-sql-built-from-text
  http.get(url);
}

class UserRepo {
  constructor(db) {
    this.db = db;
  }

  findByName(name) {
    const sql = `SELECT * FROM users WHERE name = '${name}'`;
    // ruleid: kss-js-sql-built-from-text
    return this.db.query(sql);
  }
}

// ---- kss-js-innerhtml-dynamic (CWE-79)
function innerHtmlTests(el, req) {
  // ruleid: kss-js-innerhtml-dynamic
  el.innerHTML = req.query.name;
  // ruleid: kss-js-innerhtml-dynamic
  el.innerHTML = `<b>${location.hash}</b>`;
  // ruleid: kss-js-innerhtml-dynamic
  el.insertAdjacentHTML("beforeend", location.search);
  // ok: kss-js-innerhtml-dynamic
  el.innerHTML = "<b>fixed</b>";
  // ok: kss-js-innerhtml-dynamic
  el.textContent = req.query.name;
}

// ---- kss-js-document-write-dynamic (CWE-79)
function documentWriteTests() {
  // ruleid: kss-js-document-write-dynamic
  document.write("<p>" + location.hash + "</p>");
  // ok: kss-js-document-write-dynamic
  document.write("<p>fixed</p>");
  // ok: kss-js-document-write-dynamic
  document.title = location.hash;
}

// ---- kss-js-tls-verification-disabled (CWE-295)
function tlsTests(https) {
  // ruleid: kss-js-tls-verification-disabled
  https.get("https://example.com", { rejectUnauthorized: false });
  // ruleid: kss-js-tls-verification-disabled
  process.env.NODE_TLS_REJECT_UNAUTHORIZED = "0";
  // ok: kss-js-tls-verification-disabled
  https.get("https://example.com", { rejectUnauthorized: true });
  // ok: kss-js-tls-verification-disabled
  process.env.NODE_TLS_REJECT_UNAUTHORIZED = "1";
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
