# LAPD Crime Data — SQL Server + Power BI

An end-to-end data project using real LAPD NIBRS crime data from 2024–2025. The goal was to build a proper SQL pipeline — cleaning, schema design, loading, views — and connect it to a Power BI dashboard.

📄 [View Power BI Report (PDF)](Report-%20Power%20BI/newest%20report%20.pdf)

---

## What's in the data

Two datasets pulled from the LAPD's public NIBRS (National Incident-Based Reporting System) data:

- **Offenses** — ~248,000 rows. One row per criminal offense, with fields for crime type, location, weapon, case status, and boolean flags for things like domestic violence, gang-related, hate crime, etc.
- **Victims** — ~231,000 rows. One row per victim, with demographics (age, sex, descent) and victim type (Person vs Business).

---

## Stack

- **Python / pandas** — data cleaning
- **SQL Server 2022** — database (running in Docker on Mac)
- **T-SQL** — schema, bulk import, views
- **Power BI Service** — dashboard (browser-based, CSV upload)

---

## Project structure

```
scripts/
  clean_data.py              # cleans raw CSVs, outputs tab-separated files for import
  01_create_schema.sql       # creates database, tables, seeds the Areas lookup
  02_import_and_transform.sql  # BULK INSERT into SQL Server, spot-check queries
  04_views_and_queries.sql   # 4 views for Power BI + ad-hoc queries
  export_views.sql           # SELECT * from each view (run to export CSVs for Power BI)

data/                        # raw + clean CSVs (gitignored)
```

---

## How it works

### 1. Clean the data (`clean_data.py`)

The raw LAPD CSVs have inconsistent date formats, spaces in column names, Yes/No flags instead of booleans, and duplicate records. The Python script handles all of that:

- Strips whitespace, replaces empty strings with NULL
- Parses dates, converts numeric columns
- Maps Yes/No → 1/0 for all flag columns
- Drops rows with missing primary keys and any duplicates
- Renames columns to match the SQL table schema
- Outputs two tab-separated CSVs ready for BULK INSERT

### 2. Create the schema (`01_create_schema.sql`)

Three tables:

- **Areas** — 21 LAPD geographic divisions with their bureau (Central, South, Valley, West). Static lookup, seeded manually.
- **Offenses** — fact table. `UniqueNIBRNo` is the primary key. `CaseNo` repeats because one incident can have multiple offenses.
- **Victims** — fact table. `UniqueVictimNo` is the primary key. Links back to Offenses via `CaseNo`.

Areas is normalized out of Offenses/Victims so division names live in one place instead of repeating across 250k rows.

### 3. Load the data (`02_import_and_transform.sql`)

`BULK INSERT` loads the clean tab-separated CSVs directly into the final tables. No staging tables — the Python cleaning step handles everything upfront, so the data goes straight in.

After loading, the script runs row count checks and spot queries to verify the import.

### 4. Build the views (`04_views_and_queries.sql`)

Four views that act as the data layer for Power BI:

- **vw_OffenseFull** — flat join of Offenses + Areas. Adds derived columns: year, month, day of week, and a time-of-day bucket (Night/Morning/Afternoon/Evening). This is the main table Power BI works from.
- **vw_MonthlyCrimeSummary** — pre-aggregated monthly totals including a cumulative offense count. Filtered to 2024–2025 only (the source data has some records going back to the 1920s).
- **vw_CrimeByArea** — offense counts and flag totals grouped by LAPD division.
- **vw_VictimProfile** — victim demographics joined to offense details. Person victims only (Business victims don't have age/sex/descent data).

The file also includes four standalone ad-hoc queries for things like top weapons used, case status breakdown, and bureau-level rollups.

### 5. Power BI dashboard

Since the SQL Server is running locally in Docker, a live connection to Power BI Service isn't possible without a Windows gateway. Instead, the four views were exported to CSV and uploaded directly to Power BI Service.

The dashboard includes:
- Bar chart — total incidents by LAPD division (sorted descending)
- Bar chart — offense count by day of week
- Donut chart — total incidents split by bureau (Central, Valley, South, West)
- Line chart — monthly incident trend from Jan 2024 to Oct 2025
- Line chart — unique incidents by time of day, split by victim sex (F vs M)

---

## Running it locally

1. Have SQL Server running (Docker works fine)
2. Copy the clean CSVs into the container: `docker cp data/Offenses_Clean.csv <container>:/var/opt/mssql/`
3. Run scripts in order: `01` → `02` → `04`
4. Export views to CSV using `export_views.sql`, upload to Power BI

```bash
# Clean the data first
python scripts/clean_data.py
```

---

## Data source

LAPD NIBRS data is publicly available through the Los Angeles Open Data portal.
