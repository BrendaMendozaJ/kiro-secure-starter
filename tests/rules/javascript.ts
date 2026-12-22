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
