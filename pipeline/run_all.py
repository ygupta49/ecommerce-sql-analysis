#!/usr/bin/env python3
"""Load the Olist CSVs into PostgreSQL, run the numbered analysis phases and README evidence, save each
result set to outputs/csv/, then (optionally) regenerate the charts.

    export DATABASE_URL=postgresql://user:password@localhost:5432/olist
    python pipeline/run_all.py --data-dir /path/to/olist/csvs [--skip-load] [--charts]

The data directory may hold the Kaggle names (olist_orders_dataset.csv) or the
short names (orders.csv). The database should be empty or disposable: the
load step drops and recreates the eight Olist tables.
"""
import argparse, csv, glob, os, re, sys, time
import psycopg2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TABLES = ["customers", "orders", "order_items", "order_payments", "order_reviews", "products", "sellers", "geolocation"]
MAX_ROWS_SAVED = 5000   # per result set; the per-customer RFM table is far longer


def find_csv(data_dir, table):
    for name in (f"{table}.csv", f"olist_{table}_dataset.csv"):
        p = os.path.join(data_dir, name)
        if os.path.exists(p):
            return p
    sys.exit(f"missing CSV for table {table} in {data_dir}")


def load(conn, data_dir, replace=False):
    cur = conn.cursor()
    cur.execute("SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema() AND table_name = ANY(%s)", (TABLES,))
    existing = [r[0] for r in cur.fetchall()]
    if existing and not replace:
        sys.exit("These tables already exist in this database: " + ", ".join(existing) +
                 "\nLoading would DROP and recreate them. Use a dedicated empty database, or pass --replace-tables to allow it. Nothing was changed.")
    cur.execute(open(os.path.join(ROOT, "pipeline", "schema.sql")).read())
    for t in TABLES:
        with open(find_csv(data_dir, t), encoding="utf-8") as f:
            cur.copy_expert(f"COPY {t} FROM STDIN WITH (FORMAT csv, HEADER true)", f)
        cur.execute(f"SELECT COUNT(*) FROM {t}")
        print(f"loaded {t}: {cur.fetchone()[0]:,} rows")
    conn.commit()


def statements(path):
    text = open(path, encoding="utf-8").read()
    lines = [re.sub(r"\s--.*$", "", l) for l in text.splitlines() if not l.strip().startswith("--")]
    for stmt in re.split(r";\s*(?:\n|$)", "\n".join(lines)):
        if stmt.strip():
            yield stmt.strip()


def run_sql(conn, out_dir):
    cur = conn.cursor()
    manifest = []
    # Numbered phases, including 07, share the same CSV and manifest export.
    paths = sorted(glob.glob(os.path.join(ROOT, "sql", "[0-9][0-9]_*.sql")))
    paths.append(os.path.join(ROOT, "pipeline", "readme_evidence.sql"))
    for path in paths:
        base = os.path.basename(path)[:-4]
        n = 0
        for stmt in statements(path):
            t0 = time.time()
            cur.execute(stmt)
            if cur.description is None:
                continue
            n += 1
            rows = cur.fetchall()
            name = f"{base}__q{n}"
            with open(os.path.join(out_dir, name + ".csv"), "w", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                w.writerow([d[0] for d in cur.description])
                w.writerows(rows[:MAX_ROWS_SAVED])
            manifest.append((name, len(rows), min(len(rows), MAX_ROWS_SAVED), round(time.time() - t0, 1)))
            print(f"{name}: {len(rows)} rows")
        conn.commit()
    with open(os.path.join(out_dir, "MANIFEST.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["result", "rows_returned", "rows_saved", "seconds"])
        w.writerows(manifest)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--data-dir")
    ap.add_argument("--skip-load", action="store_true")
    ap.add_argument("--replace-tables", action="store_true", help="allow dropping and recreating the 8 Olist tables if they already exist")
    ap.add_argument("--charts", action="store_true")
    a = ap.parse_args()
    url = os.environ.get("DATABASE_URL")
    if not url:
        sys.exit("set DATABASE_URL, e.g. postgresql://postgres@localhost:5432/olist")
    conn = psycopg2.connect(url)
    if not a.skip_load:
        if not a.data_dir:
            sys.exit("--data-dir is required unless --skip-load")
        load(conn, a.data_dir, a.replace_tables)
    out = os.path.join(ROOT, "outputs", "csv")
    os.makedirs(out, exist_ok=True)
    for old in glob.glob(os.path.join(out, "*.csv")):
        os.remove(old)
    run_sql(conn, out)
    if a.charts:
        import subprocess
        for script in ("generate_charts.py", "generate_new_charts.py"):
            subprocess.check_call([sys.executable, os.path.join(ROOT, script)])
