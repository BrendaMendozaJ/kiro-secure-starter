"""Demo app, VULNERABLE ON PURPOSE. LOCAL USE ONLY.
It has ONE intentional SQL injection in /search (bandit: B608).
Do not publish it or expose it to the network.
"""
import sqlite3

from flask import Flask, request

app = Flask(__name__)


def get_db():
    db = sqlite3.connect(":memory:")
    db.execute("CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT)")
    db.execute("INSERT INTO users (name) VALUES ('ana'), ('luis')")
    return db


@app.route("/search")
def search():
    name = request.args.get("name", "")
    db = get_db()
    # VULNERABLE: SQL built with an f-string (SQL injection, B608).
    query = f"SELECT id, name FROM users WHERE name = '{name}'"
    rows = db.execute(query).fetchall()
    return {"results": rows}


if __name__ == "__main__":
    # Only 127.0.0.1, no debug.
    app.run(host="127.0.0.1", port=5000, debug=False)
