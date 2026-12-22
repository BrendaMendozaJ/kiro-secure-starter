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
