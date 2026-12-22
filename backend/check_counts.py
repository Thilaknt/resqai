import sqlite3
import sys

db_path = sys.argv[1] if len(sys.argv) > 1 else 'disaster_response_dev.db'
conn = sqlite3.connect(db_path)
c = conn.cursor()
tables = [r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
print("Tables in", db_path, ":", tables)
for t in tables:
    count = c.execute(f"SELECT count(*) FROM {t}").fetchone()[0]
    print(f"  {t}: {count}")
conn.close()
