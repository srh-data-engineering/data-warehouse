#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# SRH Hochschule Heidelberg — Data Engineering 1
# Lecture 13 — Data Warehouse & OLAP Analytics
# Lab Environment Setup Script
#
# PURPOSE : Installs Python venv and writes all Python lab scripts for the
#           DuckDB-based OLAP analytics lab (no server, no Docker needed).
#
# TARGET  : Ubuntu 22.04 (VirtualBox / UTM VM on macOS or Windows host)
#
# Scripts created in ~/dw-lab/:
#   check_setup.py    — verify the environment
#   create_schema.py  — create star schema tables in lab.duckdb
#   load_data.py      — load 100,000 synthetic orders
#   olap_queries.py   — run all 4 OLAP analytics queries
#   dw_lab.py         — full pipeline (schema + load + queries + parquet)
#   lab.sh            — helper: activates venv and runs any script
#
# Usage   :
#   bash data_warehouse_setup.sh
#   cd ~/dw-lab
#   bash lab.sh check_setup.py
# ─────────────────────────────────────────────────────────────────────────────
set -e

G='\033[0;32m'; O='\033[0;33m'; R='\033[0;31m'; B='\033[1;34m'; N='\033[0m'
LAB="$HOME/dw-lab"

banner() { echo -e "\n${B}▸ $1${N}"; }
ok()     { echo -e "${G}  ✓ $1${N}"; }
warn()   { echo -e "${O}  ! $1${N}"; }

echo -e "${O}"
echo "  ╔══════════════════════════════════════════════════════════════╗"
echo "  ║   SRH Hochschule Heidelberg — Data Engineering 1           ║"
echo "  ║   Lecture 13 — Data Warehouse & OLAP Analytics             ║"
echo "  ║   Lab Setup: DuckDB (embedded OLAP — no server needed)     ║"
echo "  ╚══════════════════════════════════════════════════════════════╝"
echo -e "${N}"

# ── 0. Prompt for sudo password upfront ──────────────────────────────────────
banner "Requesting sudo privileges (enter your password once)"
sudo -v
ok "Sudo credentials cached"

# ── 1. System packages ────────────────────────────────────────────────────────
banner "Installing system packages (requires sudo)"
sudo apt-get update -qq
sudo apt-get install -y -qq python3 python3-pip python3-venv curl
ok "System packages ready"

# ── 2. Project folder ─────────────────────────────────────────────────────────
banner "Creating project folder: $LAB"
mkdir -p "$LAB"
cd "$LAB"
ok "Folder: $LAB"

# ── 3. Python virtual environment ─────────────────────────────────────────────
banner "Creating Python virtual environment"
python3 -m venv venv
source venv/bin/activate
pip install -q --upgrade pip
ok "venv ready at $LAB/venv/"

# ── 4. Python libraries ───────────────────────────────────────────────────────
banner "Installing Python libraries: duckdb"
pip install -q "duckdb>=0.10.0"
ok "duckdb installed  ($(pip show duckdb 2>/dev/null | grep Version | awk '{print $2}'))"

# ═════════════════════════════════════════════════════════════════════════════
# 5. Write lab Python scripts
# ═════════════════════════════════════════════════════════════════════════════
banner "Writing lab Python scripts"

# ── check_setup.py ────────────────────────────────────────────────────────────
cat > check_setup.py << 'PYEOF'
"""
check_setup.py — Pre-flight verification for the Data Warehouse Lab

Lecture 13 — Data Warehouse & OLAP Analytics
SRH Hochschule Heidelberg · Data Engineering 1

Checks:
  • Python version
  • duckdb library installed
  • DuckDB in-memory query works

Run:  bash lab.sh check_setup.py
"""
import sys

SEP = "=" * 60
print(SEP)
print("Data Warehouse Lab — Pre-flight Check")
print(SEP)
print(f"\nPython: {sys.version}\n")

missing = []

# ── Library check ──────────────────────────────────────────────────────────────
print("  Python libraries:")
try:
    import duckdb
    ver = duckdb.__version__
    print(f"    {'duckdb':<22} OK  (v{ver})")
except ImportError:
    print(f"    {'duckdb':<22} MISSING  → pip install duckdb")
    missing.append("duckdb")

# ── Functionality test ─────────────────────────────────────────────────────────
print("\n  DuckDB functionality:")
try:
    import duckdb
    con = duckdb.connect()
    result = con.execute("SELECT 42 AS answer, 'DuckDB works!' AS msg").fetchone()
    print(f"    In-memory query       OK  → {result[0]}, '{result[1]}'")
    count = con.execute("SELECT count(*) FROM range(1, 100001)").fetchone()[0]
    print(f"    range(1, 100001)      OK  → {count:,} rows generated in-memory")
    con.execute("CREATE TABLE t AS SELECT i, i*2.0 AS v FROM range(1,101) t(i)")
    total = con.execute("SELECT sum(v) FROM t").fetchone()[0]
    print(f"    CREATE TABLE + SUM    OK  → sum={total:,.0f}")
    con.close()
except Exception as e:
    print(f"    DuckDB query          FAIL — {e}")
    missing.append("DuckDB query")

print()
if missing:
    print(f"[!] Issues found: {', '.join(missing)}")
    print("    Re-run:  bash data_warehouse_setup.sh")
else:
    print(SEP)
    print("All checks passed — DuckDB ready for the lab!")
    print(SEP)
    print("\n  Run the labs step by step:")
    print("    bash lab.sh create_schema.py   # create star schema tables")
    print("    bash lab.sh load_data.py       # load 100,000 synthetic orders")
    print("    bash lab.sh olap_queries.py    # run OLAP analytics queries")
    print("\n  Or run the full pipeline in one command:")
    print("    bash lab.sh dw_lab.py")
PYEOF
ok "check_setup.py written"

# ── create_schema.py ──────────────────────────────────────────────────────────
cat > create_schema.py << 'PYEOF'
"""
create_schema.py — Build the Star Schema (Lecture 13 Lab, Part 1 Step 1)

Lecture 13 — Data Warehouse & OLAP Analytics
SRH Hochschule Heidelberg · Data Engineering 1

Creates the e-commerce star schema in lab.duckdb:
  dim_customer  — who bought
  dim_product   — what they bought
  dim_date      — when they bought (date hierarchy)
  dim_campaign  — which marketing campaign
  fact_orders   — central fact table (100,000 rows loaded by load_data.py)

Run:  bash lab.sh create_schema.py
"""
import duckdb, os

SEP = "=" * 60
LAB = os.path.expanduser("~/dw-lab")
DB  = os.path.join(LAB, "lab.duckdb")

print(SEP)
print("Step 1 — Create Star Schema")
print("Lecture 13: Fact + Dimension tables (DW design pattern)")
print(SEP)

con = duckdb.connect(DB)

con.execute("""
    CREATE TABLE IF NOT EXISTS dim_customer (
        customer_id  INTEGER PRIMARY KEY,
        name         VARCHAR,
        country      VARCHAR,       -- DE, AT, CH, FR, NL
        age_group    VARCHAR,       -- '18-25','26-35','36-50','51+'
        channel      VARCHAR        -- acquisition: organic, paid_search, social
    )
""")
print("  ✓ dim_customer created")

con.execute("""
    CREATE TABLE IF NOT EXISTS dim_product (
        product_id   INTEGER PRIMARY KEY,
        name         VARCHAR,
        category     VARCHAR,       -- Shoes, Dresses, Sportswear, Accessories
        brand        VARCHAR,
        price_eur    DECIMAL(10,2)
    )
""")
print("  ✓ dim_product created")

con.execute("""
    CREATE TABLE IF NOT EXISTS dim_date (
        date_id      INTEGER PRIMARY KEY,  -- YYYYMMDD
        full_date    DATE,
        year         INTEGER,
        quarter      INTEGER,
        month        INTEGER,
        month_name   VARCHAR,
        day_of_week  VARCHAR
    )
""")
print("  ✓ dim_date created")

con.execute("""
    CREATE TABLE IF NOT EXISTS dim_campaign (
        campaign_id  INTEGER PRIMARY KEY,
        name         VARCHAR,
        channel      VARCHAR,
        budget_eur   DECIMAL(10,2)
    )
""")
print("  ✓ dim_campaign created")

con.execute("""
    CREATE TABLE IF NOT EXISTS fact_orders (
        order_id     INTEGER PRIMARY KEY,
        customer_id  INTEGER REFERENCES dim_customer,
        product_id   INTEGER REFERENCES dim_product,
        date_id      INTEGER REFERENCES dim_date,
        campaign_id  INTEGER,
        quantity     INTEGER,
        unit_price   DECIMAL(10,2),
        revenue_eur  DECIMAL(10,2),
        is_returned  BOOLEAN
    )
""")
print("  ✓ fact_orders created")

tables = con.execute("SHOW TABLES").fetchall()
con.close()

print(f"\n  Tables in {DB}:")
for t in tables:
    print(f"    {t[0]}")
print(f"\n  Schema created.  Next: bash lab.sh load_data.py")
PYEOF
ok "create_schema.py written"

# ── load_data.py ──────────────────────────────────────────────────────────────
cat > load_data.py << 'PYEOF'
"""
load_data.py — Populate the Star Schema (Lecture 13 Lab, Part 1 Step 2)

Lecture 13 — Data Warehouse & OLAP Analytics
SRH Hochschule Heidelberg · Data Engineering 1

Inserts synthetic data using DuckDB's built-in generator functions:
  dim_customer:  100 rows  (5 countries × 4 age groups × 3 channels)
  dim_product:   20 rows   (4 categories × 5 brands, prices €20-€94)
  dim_date:      365 rows  (all of 2023)
  dim_campaign:  5 rows    (email, paid_search, social, display campaigns)
  fact_orders:   100,000 rows (~14% return rate)

Run:  bash lab.sh load_data.py
"""
import duckdb, os, time

SEP = "=" * 60
LAB = os.path.expanduser("~/dw-lab")
DB  = os.path.join(LAB, "lab.duckdb")

print(SEP)
print("Step 2 — Load 100,000 Synthetic Orders")
print("Using DuckDB range() generator — no CSV files needed")
print(SEP)

con = duckdb.connect(DB)

# Check schema exists
tables = [t[0] for t in con.execute("SHOW TABLES").fetchall()]
if "fact_orders" not in tables:
    print("[ERR] Schema not found. Run create_schema.py first:")
    print("      bash lab.sh create_schema.py")
    raise SystemExit(1)

t0 = time.time()

print("\n  Inserting dim_customer (100 rows)...")
con.execute("DELETE FROM dim_customer WHERE 1=1")
con.execute("""
    INSERT INTO dim_customer
    SELECT i,
        'Customer_' || i,
        (['DE','AT','CH','FR','NL'])[1 + (i % 5)],
        (['18-25','26-35','36-50','51+'])[1 + (i % 4)],
        (['organic','paid_search','social'])[1 + (i % 3)]
    FROM range(1, 101) t(i)
""")
n = con.execute("SELECT count(*) FROM dim_customer").fetchone()[0]
print(f"  ✓ dim_customer: {n} rows")

print("  Inserting dim_product (20 rows)...")
con.execute("DELETE FROM dim_product WHERE 1=1")
con.execute("""
    INSERT INTO dim_product
    SELECT i,
        'Product_' || i,
        (['Shoes','Dresses','Sportswear','Accessories'])[1 + (i % 4)],
        (['Nike','Adidas','Zalando','H&M','Zara'])[1 + (i % 5)],
        round(20 + (i * 3.7), 2)
    FROM range(1, 21) t(i)
""")
n = con.execute("SELECT count(*) FROM dim_product").fetchone()[0]
print(f"  ✓ dim_product: {n} rows")

print("  Inserting dim_date (365 rows — all of 2023)...")
con.execute("DELETE FROM dim_date WHERE 1=1")
con.execute("""
    INSERT INTO dim_date
    SELECT cast(strftime(d, '%Y%m%d') AS INTEGER), d,
        year(d), quarter(d), month(d), monthname(d), dayname(d)
    FROM (SELECT unnest(generate_series(
        DATE '2023-01-01', DATE '2023-12-31', INTERVAL '1 day'
    )) d)
""")
n = con.execute("SELECT count(*) FROM dim_date").fetchone()[0]
print(f"  ✓ dim_date: {n} rows")

print("  Inserting dim_campaign (5 rows)...")
con.execute("DELETE FROM dim_campaign WHERE 1=1")
con.execute("""
    INSERT INTO dim_campaign VALUES
        (1, 'Winter Sale',       'email',        50000),
        (2, 'Spring Collection', 'paid_search',  80000),
        (3, 'Summer Flash',      'social',        35000),
        (4, 'Back to School',    'display',       60000),
        (5, 'Black Friday',      'email',        120000)
""")
n = con.execute("SELECT count(*) FROM dim_campaign").fetchone()[0]
print(f"  ✓ dim_campaign: {n} rows")

print("  Inserting fact_orders (100,000 rows)...")
con.execute("DELETE FROM fact_orders WHERE 1=1")
con.execute("""
    INSERT INTO fact_orders
    SELECT
        i, 1 + (i % 100), 1 + (i % 20),
        cast(strftime(DATE '2023-01-01' + INTERVAL ((i % 365) || ' days'), '%Y%m%d') AS INTEGER),
        1 + (i % 5), 1 + (i % 3), p.price_eur,
        round(p.price_eur * (1 + (i % 3)), 2),
        (i % 7 = 0)
    FROM range(1, 100001) t(i)
    JOIN dim_product p ON p.product_id = 1 + (i % 20)
""")
n = con.execute("SELECT count(*) FROM fact_orders").fetchone()[0]
print(f"  ✓ fact_orders: {n:,} rows (~14% return rate)")

elapsed = time.time() - t0
print(f"\n  Total load time: {elapsed:.1f}s")
print(f"\n  Row counts:")
for tbl in ["dim_customer","dim_product","dim_date","dim_campaign","fact_orders"]:
    rows = con.execute(f"SELECT count(*) FROM {tbl}").fetchone()[0]
    print(f"    {tbl:<18}  {rows:>8,} rows")

con.close()
print(f"\n  Data loaded into {DB}")
print(f"  Next: bash lab.sh olap_queries.py")
PYEOF
ok "load_data.py written"

# ── olap_queries.py ───────────────────────────────────────────────────────────
cat > olap_queries.py << 'PYEOF'
"""
olap_queries.py — Run OLAP Analytics Queries (Lecture 13 Lab, Part 2)

Lecture 13 — Data Warehouse & OLAP Analytics
SRH Hochschule Heidelberg · Data Engineering 1

Runs the 4 OLAP queries from the lecture against lab.duckdb.
Requires: bash lab.sh create_schema.py && bash lab.sh load_data.py

Queries:
  1. Revenue by country and quarter  (GROUP BY + multi-table JOIN)
  2. Return rate by category & age   (CASE WHEN + COUNT)
  3. Month-over-month growth          (LAG window function)
  4. Top-3 products per country       (RANK OVER PARTITION BY)

Run:  bash lab.sh olap_queries.py
"""
import duckdb, os, time

SEP  = "=" * 68
LAB  = os.path.expanduser("~/dw-lab")
DB   = os.path.join(LAB, "lab.duckdb")

print(SEP)
print("  OLAP Queries — DuckDB Analytical Workloads")
print("  Lecture 13: Queries that would cripple an OLTP database")
print(SEP)

con = duckdb.connect(DB)

n = con.execute("SELECT count(*) FROM fact_orders").fetchone()[0]
if n == 0:
    print("[ERR] No data found. Run load_data.py first:")
    print("      bash lab.sh load_data.py")
    raise SystemExit(1)
print(f"\n[OK] Connected to {DB} — {n:,} fact_orders ready\n")

# ── Query 1: Revenue by country and quarter ────────────────────────────────────
print("─" * 68)
print("  Query 1: Revenue by country and quarter")
print("  (GROUP BY + multi-table JOIN across 100,000 rows)")
print("─" * 68)
t0 = time.time()
rows = con.execute("""
    SELECT
        c.country,
        d.quarter,
        round(sum(o.revenue_eur), 2)   AS total_revenue,
        count(o.order_id)              AS num_orders,
        round(avg(o.revenue_eur), 2)   AS avg_order_value
    FROM fact_orders o
    JOIN dim_customer c ON c.customer_id = o.customer_id
    JOIN dim_date     d ON d.date_id     = o.date_id
    GROUP BY c.country, d.quarter
    ORDER BY c.country, d.quarter
""").fetchall()
q1t = time.time() - t0
print(f"\n  {'Country':<8}  {'Q':>2}  {'Total Revenue':>14}  {'Orders':>8}  {'Avg Order':>10}")
print(f"  {'─'*8}  {'─'*2}  {'─'*14}  {'─'*8}  {'─'*10}")
prev = None
for row in rows:
    if row[0] != prev and prev is not None:
        print()
    prev = row[0]
    print(f"  {row[0]:<8}  Q{row[1]}  €{row[2]:>13,.2f}  {row[3]:>8,}  €{row[4]:>9,.2f}")
print(f"\n  → {q1t*1000:.1f} ms on {n:,} rows (columnar scan)")

# ── Query 2: Return rate ───────────────────────────────────────────────────────
print("\n" + "─" * 68)
print("  Query 2: Return rate by product category and age group")
print("  (CASE WHEN aggregation — which segment returns most)")
print("─" * 68)
t0 = time.time()
rows = con.execute("""
    SELECT
        p.category, c.age_group,
        count(*)                                                                   AS orders,
        sum(CASE WHEN o.is_returned THEN 1 ELSE 0 END)                             AS returns,
        round(100.0 * sum(CASE WHEN o.is_returned THEN 1 ELSE 0 END) / count(*), 1) AS return_pct
    FROM fact_orders o
    JOIN dim_product  p ON p.product_id  = o.product_id
    JOIN dim_customer c ON c.customer_id = o.customer_id
    GROUP BY p.category, c.age_group
    ORDER BY return_pct DESC
    LIMIT 8
""").fetchall()
q2t = time.time() - t0
print(f"\n  {'Category':<14}  {'Age Group':<10}  {'Orders':>8}  {'Returns':>8}  {'Rate':>7}")
print(f"  {'─'*14}  {'─'*10}  {'─'*8}  {'─'*8}  {'─'*7}")
for row in rows:
    print(f"  {row[0]:<14}  {row[1]:<10}  {row[2]:>8,}  {row[3]:>8,}  {row[4]:>6.1f}%")
print(f"\n  → {q2t*1000:.1f} ms (top 8 shown)")

# ── Query 3: Month-over-month growth (LAG) ─────────────────────────────────────
print("\n" + "─" * 68)
print("  Query 3: Month-over-month revenue growth (LAG window function)")
print("  LAG(revenue) reads the previous row — unavailable in OLTP SQL")
print("─" * 68)
t0 = time.time()
rows = con.execute("""
    WITH monthly AS (
        SELECT d.year, d.month, d.month_name, sum(o.revenue_eur) AS revenue
        FROM fact_orders o JOIN dim_date d ON d.date_id = o.date_id
        GROUP BY d.year, d.month, d.month_name
    )
    SELECT
        month_name,
        round(revenue, 2)                                       AS revenue,
        round(lag(revenue) OVER (ORDER BY year, month), 2)     AS prev_month,
        round(100.0 * (revenue - lag(revenue) OVER (ORDER BY year, month))
               / lag(revenue) OVER (ORDER BY year, month), 1)  AS mom_growth_pct
    FROM monthly ORDER BY year, month
""").fetchall()
q3t = time.time() - t0
print(f"\n  {'Month':<12}  {'Revenue':>14}  {'Prev Month':>14}  {'MoM Growth':>12}")
print(f"  {'─'*12}  {'─'*14}  {'─'*14}  {'─'*12}")
for row in rows:
    prev = f"€{row[2]:>13,.2f}" if row[2] else "   (first month)"
    mom  = f"{row[3]:>+10.1f}%" if row[3] else "            —"
    print(f"  {row[0]:<12}  €{row[1]:>13,.2f}  {prev}  {mom}")
print(f"\n  → {q3t*1000:.1f} ms with LAG() window function")

# ── Query 4: Top-3 products per country (RANK) ─────────────────────────────────
print("\n" + "─" * 68)
print("  Query 4: Top-3 products per country (RANK OVER PARTITION BY)")
print("  Window function partitions the ranking independently per country")
print("─" * 68)
t0 = time.time()
rows = con.execute("""
    SELECT * FROM (
        SELECT
            c.country, p.name AS product, p.category,
            round(sum(o.revenue_eur), 2) AS revenue,
            RANK() OVER (PARTITION BY c.country ORDER BY sum(o.revenue_eur) DESC) AS rnk
        FROM fact_orders o
        JOIN dim_customer c ON c.customer_id = o.customer_id
        JOIN dim_product  p ON p.product_id  = o.product_id
        GROUP BY c.country, p.name, p.category
    ) ranked WHERE rnk <= 3 ORDER BY country, rnk
""").fetchall()
q4t = time.time() - t0
print(f"\n  {'Country':<8}  {'Rank':>5}  {'Product':<12}  {'Category':<14}  {'Revenue':>14}")
print(f"  {'─'*8}  {'─'*5}  {'─'*12}  {'─'*14}  {'─'*14}")
prev_country = None
for row in rows:
    if row[0] != prev_country and prev_country is not None:
        print()
    prev_country = row[0]
    print(f"  {row[0]:<8}  #{row[4]:<4}  {row[1]:<12}  {row[2]:<14}  €{row[3]:>13,.2f}")
print(f"\n  → {q4t*1000:.1f} ms with RANK() OVER PARTITION BY")

total_ms = (q1t + q2t + q3t + q4t) * 1000
print(f"\n{SEP}")
print(f"  All 4 OLAP queries completed in {total_ms:.1f} ms total")
print(f"  Run the full pipeline: bash lab.sh dw_lab.py")

con.close()
PYEOF
ok "olap_queries.py written"

# ── dw_lab.py ─────────────────────────────────────────────────────────────────
cat > dw_lab.py << 'PYEOF'
"""
dw_lab.py — Full Data Warehouse Lab Pipeline (Lecture 13)

Lecture 13 — Data Warehouse & OLAP Analytics
SRH Hochschule Heidelberg · Data Engineering 1

Runs the full lab in one command:
  STEP 1: Create the star schema (dim + fact tables)
  STEP 2: Load 100,000 synthetic e-commerce orders
  STEP 3: Run all 4 OLAP analytics queries
  STEP 4: Export monthly revenue to Parquet + compare vs CSV

This is the same as running create_schema.py → load_data.py →
olap_queries.py in sequence, but all in one persistent lab.duckdb file.

Run:  bash lab.sh dw_lab.py
"""
import duckdb, os, time

SEP  = "═" * 68
LAB  = os.path.expanduser("~/dw-lab")
DB   = os.path.join(LAB, "lab.duckdb")

def section(n, title):
    print(f"\n{'─'*68}")
    print(f"  STEP {n} — {title}")
    print(f"{'─'*68}")

print(SEP)
print("  SRH Data Engineering 1 — Lecture 13 Lab")
print("  Data Warehouse & OLAP Analytics — Full Pipeline")
print(SEP)

con = duckdb.connect(DB)

# ── STEP 1: Schema ─────────────────────────────────────────────────────────────
section(1, "Create Star Schema (dim + fact tables)")

for sql, name in [
    ("CREATE TABLE IF NOT EXISTS dim_customer (customer_id INTEGER PRIMARY KEY, name VARCHAR, country VARCHAR, age_group VARCHAR, channel VARCHAR)", "dim_customer"),
    ("CREATE TABLE IF NOT EXISTS dim_product (product_id INTEGER PRIMARY KEY, name VARCHAR, category VARCHAR, brand VARCHAR, price_eur DECIMAL(10,2))", "dim_product"),
    ("CREATE TABLE IF NOT EXISTS dim_date (date_id INTEGER PRIMARY KEY, full_date DATE, year INTEGER, quarter INTEGER, month INTEGER, month_name VARCHAR, day_of_week VARCHAR)", "dim_date"),
    ("CREATE TABLE IF NOT EXISTS dim_campaign (campaign_id INTEGER PRIMARY KEY, name VARCHAR, channel VARCHAR, budget_eur DECIMAL(10,2))", "dim_campaign"),
    ("CREATE TABLE IF NOT EXISTS fact_orders (order_id INTEGER PRIMARY KEY, customer_id INTEGER REFERENCES dim_customer, product_id INTEGER REFERENCES dim_product, date_id INTEGER REFERENCES dim_date, campaign_id INTEGER, quantity INTEGER, unit_price DECIMAL(10,2), revenue_eur DECIMAL(10,2), is_returned BOOLEAN)", "fact_orders"),
]:
    con.execute(sql)
    print(f"  ✓ {name}")

# ── STEP 2: Load data ──────────────────────────────────────────────────────────
section(2, "Load 100,000 Synthetic Orders")

t0 = time.time()
for tbl in ["fact_orders","dim_customer","dim_product","dim_date","dim_campaign"]:
    con.execute(f"DELETE FROM {tbl} WHERE 1=1")

con.execute("""
    INSERT INTO dim_customer SELECT i, 'Customer_'||i,
        (['DE','AT','CH','FR','NL'])[1+(i%5)], (['18-25','26-35','36-50','51+'])[1+(i%4)],
        (['organic','paid_search','social'])[1+(i%3)]
    FROM range(1,101) t(i)
""")
con.execute("""
    INSERT INTO dim_product SELECT i, 'Product_'||i,
        (['Shoes','Dresses','Sportswear','Accessories'])[1+(i%4)],
        (['Nike','Adidas','Zalando','H&M','Zara'])[1+(i%5)], round(20+(i*3.7),2)
    FROM range(1,21) t(i)
""")
con.execute("""
    INSERT INTO dim_date SELECT cast(strftime(d,'%Y%m%d') AS INTEGER), d,
        year(d), quarter(d), month(d), monthname(d), dayname(d)
    FROM (SELECT unnest(generate_series(DATE '2023-01-01', DATE '2023-12-31',
                                        INTERVAL '1 day')) d)
""")
con.execute("""
    INSERT INTO dim_campaign VALUES
        (1,'Winter Sale','email',50000),(2,'Spring Collection','paid_search',80000),
        (3,'Summer Flash','social',35000),(4,'Back to School','display',60000),
        (5,'Black Friday','email',120000)
""")
con.execute("""
    INSERT INTO fact_orders
    SELECT i, 1+(i%100), 1+(i%20),
        cast(strftime(DATE '2023-01-01'+INTERVAL((i%365)||' days'),'%Y%m%d') AS INTEGER),
        1+(i%5), 1+(i%3), p.price_eur, round(p.price_eur*(1+(i%3)),2), (i%7=0)
    FROM range(1,100001) t(i) JOIN dim_product p ON p.product_id=1+(i%20)
""")
load_time = time.time() - t0
n = con.execute("SELECT count(*) FROM fact_orders").fetchone()[0]
print(f"  Loaded {n:,} fact rows in {load_time:.1f}s")
for tbl in ["dim_customer","dim_product","dim_date","dim_campaign","fact_orders"]:
    rows = con.execute(f"SELECT count(*) FROM {tbl}").fetchone()[0]
    print(f"    {tbl:<18}  {rows:>8,} rows")

# ── STEP 3: OLAP Queries ───────────────────────────────────────────────────────
section(3, "OLAP Analytics Queries")

q_times = []
for q_num, label, sql in [
    (1, "Revenue by country and quarter", """
        SELECT c.country, d.quarter, round(sum(o.revenue_eur),2) AS revenue, count(*) AS orders
        FROM fact_orders o JOIN dim_customer c ON c.customer_id=o.customer_id
        JOIN dim_date d ON d.date_id=o.date_id
        GROUP BY c.country, d.quarter ORDER BY c.country, d.quarter LIMIT 5
    """),
    (2, "Top 5 high return-rate segments", """
        SELECT p.category, c.age_group,
            round(100.0*sum(CASE WHEN o.is_returned THEN 1 ELSE 0 END)/count(*),1) AS return_pct
        FROM fact_orders o JOIN dim_product p ON p.product_id=o.product_id
        JOIN dim_customer c ON c.customer_id=o.customer_id
        GROUP BY p.category, c.age_group ORDER BY return_pct DESC LIMIT 5
    """),
    (3, "Monthly revenue with MoM growth (LAG)", """
        WITH m AS (
            SELECT d.month, d.month_name, sum(o.revenue_eur) AS rev
            FROM fact_orders o JOIN dim_date d ON d.date_id=o.date_id
            GROUP BY d.year, d.month, d.month_name
        )
        SELECT month_name, round(rev,2) AS revenue,
            round(100.0*(rev-lag(rev) OVER (ORDER BY month))/lag(rev) OVER (ORDER BY month),1) AS mom_pct
        FROM m ORDER BY month LIMIT 6
    """),
    (4, "Top-3 products per country (RANK)", """
        SELECT * FROM (
            SELECT c.country, p.name AS product,
                round(sum(o.revenue_eur),2) AS revenue,
                RANK() OVER (PARTITION BY c.country ORDER BY sum(o.revenue_eur) DESC) AS rnk
            FROM fact_orders o JOIN dim_customer c ON c.customer_id=o.customer_id
            JOIN dim_product p ON p.product_id=o.product_id
            GROUP BY c.country, p.name
        ) r WHERE rnk<=3 ORDER BY country, rnk LIMIT 6
    """),
]:
    t0 = time.time()
    rows = con.execute(sql).fetchall()
    qt = time.time() - t0
    q_times.append(qt)
    print(f"\n  Query {q_num}: {label}  ({qt*1000:.1f} ms)")
    print(f"  {'─'*60}")
    for r in rows:
        print(f"    {r}")

# ── STEP 4: Parquet export ─────────────────────────────────────────────────────
section(4, "Export to Parquet + Compare vs CSV")

parquet_path = os.path.join(LAB, "revenue.parquet")
csv_path     = os.path.join(LAB, "revenue.csv")

con.execute(f"""
    COPY (
        WITH m AS (
            SELECT d.year, d.month, d.month_name, sum(o.revenue_eur) AS revenue
            FROM fact_orders o JOIN dim_date d ON d.date_id=o.date_id
            GROUP BY d.year, d.month, d.month_name
        )
        SELECT month_name, round(revenue,2) AS revenue,
            round(lag(revenue) OVER (ORDER BY year, month),2) AS prev_month,
            round(100.0*(revenue-lag(revenue) OVER (ORDER BY year, month))
                   /lag(revenue) OVER (ORDER BY year, month),1) AS mom_growth_pct
        FROM m ORDER BY year, month
    ) TO '{parquet_path}' (FORMAT PARQUET)
""")
con.execute(f"""
    COPY (
        WITH m AS (
            SELECT d.year, d.month, d.month_name, sum(o.revenue_eur) AS revenue
            FROM fact_orders o JOIN dim_date d ON d.date_id=o.date_id
            GROUP BY d.year, d.month, d.month_name
        )
        SELECT month_name, round(revenue,2) AS revenue,
            round(lag(revenue) OVER (ORDER BY year, month),2) AS prev_month,
            round(100.0*(revenue-lag(revenue) OVER (ORDER BY year, month))
                   /lag(revenue) OVER (ORDER BY year, month),1) AS mom_growth_pct
        FROM m ORDER BY year, month
    ) TO '{csv_path}' (FORMAT CSV, HEADER)
""")
pq_sz  = os.path.getsize(parquet_path)
csv_sz = os.path.getsize(csv_path)
rows_pq = con.execute(f"SELECT * FROM read_parquet('{parquet_path}')").fetchall()

print(f"  Exported to {parquet_path}")
print(f"  Parquet size:  {pq_sz:>8,} bytes")
print(f"  CSV size:      {csv_sz:>8,} bytes  ({csv_sz/pq_sz:.1f}× larger than Parquet)")
print(f"  Rows in Parquet: {len(rows_pq)}")
print(f"\n  Parquet advantages:")
print(f"    • Columnar: analytical tools only scan the columns they need")
print(f"    • Compressed: typically 3-10× smaller than CSV at scale")
print(f"    • Schema-embedded: no separate DDL or header guessing")
print(f"    • Language-agnostic: Python, Spark, BigQuery, Hive all read Parquet")

con.close()

# ── Summary ────────────────────────────────────────────────────────────────────
total_q = sum(q_times) * 1000
print(f"\n{SEP}")
print(f"  LECTURE 13 LAB — COMPLETE")
print(SEP)
print(f"""
  Star schema:         5 tables, 100,000+ rows total
  OLAP query times:
    Revenue × country:   {q_times[0]*1000:>6.1f} ms
    Return rate:         {q_times[1]*1000:>6.1f} ms
    MoM growth (LAG):    {q_times[2]*1000:>6.1f} ms
    Top-3/country (RANK):{q_times[3]*1000:>6.1f} ms
    Total OLAP time:     {total_q:>6.1f} ms on 100,000 fact rows

  KEY INSIGHT:
    DuckDB ran 4 complex GROUP BY + window function queries across
    100,000 rows in {total_q:.1f} ms total — in a single Python process,
    with zero server setup.

    A production OLTP PostgreSQL running the same queries under
    live write load would take seconds (or block application transactions).
    This is exactly why analytical workloads belong in a separate OLAP
    system — the Data Warehouse.

  Parquet files:  {parquet_path}
                  {csv_path}
""")
PYEOF
ok "dw_lab.py written"

# ── lab.sh helper ─────────────────────────────────────────────────────────────
cat > "$LAB/lab.sh" << SHEOF
#!/usr/bin/env bash
# Run any lab Python script with the venv automatically activated
# Usage:  bash lab.sh <script.py>
# Example: bash lab.sh dw_lab.py
set -e
cd "$LAB"
source "$LAB/venv/bin/activate"
python3 "\$1"
SHEOF
chmod +x "$LAB/lab.sh"
ok "lab.sh helper script created"

# ═════════════════════════════════════════════════════════════════════════════
# 6. Pre-flight check
# ═════════════════════════════════════════════════════════════════════════════
banner "Running pre-flight check"
python3 check_setup.py

# ══ Done ══════════════════════════════════════════════════════════════════════
echo ""
echo -e "${G}╔══════════════════════════════════════════════════════════════╗${N}"
echo -e "${G}║   SRH — Lecture 13 Lab environment ready!                  ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Activate environment (once per terminal session):         ║${N}"
echo -e "${G}║     cd ~/dw-lab                                             ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Verify everything is working:                             ║${N}"
echo -e "${G}║     bash lab.sh check_setup.py                              ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Run the OLAP lab step by step:                            ║${N}"
echo -e "${G}║     bash lab.sh create_schema.py   # create star schema     ║${N}"
echo -e "${G}║     bash lab.sh load_data.py       # load 100,000 orders    ║${N}"
echo -e "${G}║     bash lab.sh olap_queries.py    # run OLAP queries       ║${N}"
echo -e "${G}╠══════════════════════════════════════════════════════════════╣${N}"
echo -e "${G}║   Or full pipeline in one command:                          ║${N}"
echo -e "${G}║     bash lab.sh dw_lab.py                                   ║${N}"
echo -e "${G}╚══════════════════════════════════════════════════════════════╝${N}"
echo ""
