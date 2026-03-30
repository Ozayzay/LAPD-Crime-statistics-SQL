# LAPD Crime Data (NIBRS) — SQL Project Summary

## Project Goal
Build a portfolio-quality SQL Server project using real LAPD crime data (NIBRS system). The pipeline goes: raw CSVs → Python cleaning → SQL Server database → T-SQL scripts (schema, stored procedures, views, indexes) → eventually Power BI dashboards.

## Background Context
- This project replaced an earlier healthcare dataset that was synthetically generated with uniform distributions (every column was evenly split — useless for dashboards). An EDA confirmed this with chi-square tests showing p-values > 0.05 across all categorical columns.
- The LAPD NIBRS data was chosen because it's real government data, updated bi-weekly, has natural variation/skew, and provides two related tables with a natural JOIN key.
- The user is learning SQL/T-SQL (hasn't used it in 2 years), so explanations of concepts are important.

## What's Been Completed

### 1. Data Files (in `data/` folder)

**Raw CSVs (originals from data.lacity.org):**
- `LAPD_NIBRS_Offenses_Dataset_2024_to_2025_20260328.csv` — 248,666 rows, 28 columns. Each row is one criminal offense.
- `LAPD_NIBRS_Victims_Dataset.csv` — 231,261 rows, 16 columns. Each row is one victim.

**Clean CSVs (output of Python cleaning script):**
- `Offenses_Clean.csv` — 248,665 rows. Dates parsed, Yes/No → 1/0, columns renamed to match SQL table names, AreaName dropped, empty strings → NaN.
- `Victims_Clean.csv` — 231,260 rows. Same cleaning applied.

Key data notes:
- The two CSVs link via `CaseNo` (one case can have multiple offenses AND multiple victims).
- Offenses dates were in format `"2025 Aug 14 12:00:00 AM"`, Victims dates were `"09/12/2025 12:00:00 AM"` — both parsed by Python.
- ~45,944 victims (19.9%) have NULL age/sex/descent because they're Business victims, not Person victims.
- 21 LAPD geographic divisions (areas 1-21), grouped into 4 bureaus: Central, South, Valley, West.
- Date range: 2024-2025 (with a few historical outlier dates back to 1920).
- VictSex values: M, F, N, TFBM, TMBF, U.
- VictimType values: Person, Business, Financial Institution, Government, Health Facility, Individual, Law Enforcement Officer, Other, Religious Organization, Society (Public), Unknown.

### 2. Scripts (in `scripts/` folder)

All scripts are written and ready to execute. They should be run in order.

#### `clean_data.py` — Python/pandas data cleaning
- Reads both raw CSVs with `dtype=str`
- Strips whitespace from all text columns
- Replaces empty strings with `pd.NA`
- Parses dates using `pd.to_datetime(format='mixed')`
- Converts numeric columns (Time OCC, AREA, Age, etc.) with `pd.to_numeric(errors='coerce')`
- Converts Yes/No flag columns to 1/0 integers
- Renames columns to match SQL table column names (no spaces/brackets)
- Drops AreaName (it lives in the Areas lookup table instead)
- Saves clean CSVs to `data/Offenses_Clean.csv` and `data/Victims_Clean.csv`
- **Already executed successfully** — clean CSVs exist in the data folder.

#### `01_create_schema.sql` — Database and table creation
- Creates database `LAPDCrime`
- Creates 3 tables:
  - `dbo.Areas` (21 rows) — lookup/dimension table with AreaID (PK), AreaName, Bureau
  - `dbo.Offenses` (fact table) — PK: UniqueNIBRNo, FK: AreaID → Areas. 27 columns including 8 BIT flag columns (DomesticViolence, HateCrime, GangRelated, etc.)
  - `dbo.Victims` (fact table) — PK: UniqueVictimNo, FK: AreaID → Areas. 15 columns including victim demographics (VictAge, VictSex, VictDescent, VictimType)
- Offenses and Victims link via CaseNo (not a formal FK because CaseNo isn't unique in either table — it's a many-to-many through query JOINs)
- Populates the Areas table with all 21 LAPD divisions and their bureau assignments via INSERT
- Uses T-SQL: USE/GO, IF DB_ID checks, ALTER DATABASE SET SINGLE_USER, CLUSTERED PKs

#### `02_import_and_transform.sql` — Import clean CSVs
- Simplified version (Python already cleaned the data)
- Provides two import options: SSMS Import Wizard (GUI) or BULK INSERT (T-SQL, paths need updating)
- Verification queries: row counts, spot-checks, JOIN test between Offenses/Victims/Areas, distinct value counts
- No staging tables needed since Python handled the cleaning

#### `03_stored_procedures.sql` — 5 stored procedures
1. `usp_GetCrimeSummaryByDateRange(@StartDate, @EndDate)` — Overall + by-area crime summary. Shows: parameters, RAISERROR validation, aggregation, JOIN.
2. `usp_GetTopOffensesByArea(@AreaName, @TopN=10)` — Top N offenses in a division. Shows: CTE, ROW_NUMBER() window function, default parameters.
3. `usp_GetVictimDemographics(@CrimeAgainst='Person')` — Age/gender/ethnicity breakdown. Shows: multi-table JOIN (Offenses→Victims via CaseNo), CASE for age bucketing, multiple result sets.
4. `usp_CompareCrimeAcrossPeriods(@Period1Start/End, @Period2Start/End)` — Period-over-period comparison. Shows: multiple CTEs, UNION ALL, percentage change calculation, COALESCE.
5. `usp_UpsertOffense(...)` — Insert or update an offense. Shows: TRY/CATCH, BEGIN TRANSACTION/COMMIT/ROLLBACK, IF EXISTS, OUTPUT parameter, UPSERT pattern.
- Includes commented-out test calls at the bottom.

#### `04_views_and_queries.sql` — 4 views + 4 ad-hoc queries
Views (main Power BI data sources):
1. `vw_OffenseFull` — Flat join of Offenses + Areas with derived columns (OccurredYear, YearMonth, DayOfWeek, TimeOfDay bucket). The main data source for Power BI.
2. `vw_MonthlyCrimeSummary` — Pre-aggregated monthly trends (offenses, shootings, DV, gang, hate crimes).
3. `vw_CrimeByArea` — Aggregated by LAPD division with crime category breakdown.
4. `vw_VictimProfile` — Victims joined to Offenses and Areas, filtered to Person victims only, with AgeGroup buckets.

Ad-hoc queries: time-of-day analysis, top 10 weapons, case status breakdown, bureau-level rollup.

#### `05_indexes.sql` — 7 non-clustered indexes
Offenses table (4): DateOccurred, CaseNo, AreaID, CrimeAgainst
Victims table (3): CaseNo, AreaID, VictimType
Each index has INCLUDE columns covering what the views/SPs typically SELECT. Verification query at the end lists all indexes.

### 3. Infrastructure Setup

**Docker container running SQL Server 2022:**
- Container name: `sql_server`
- Image: `mcr.microsoft.com/mssql/server:2022-latest`
- Port: `1433` (mapped to localhost:1433)
- Login: `sa` / `Epicstoicninja11@@`
- Platform note: running AMD64 image on Apple Silicon via emulation (works fine, confirmed with SELECT @@VERSION)
- Start command used: `docker run -d --name sql_server -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=Epicstoicninja11@@" -p 1433:1433 mcr.microsoft.com/mssql/server:2022-latest`
- Useful commands: `docker start sql_server`, `docker stop sql_server`, `docker ps`

**Cursor MSSQL Extension:**
- Installed: SQL Server (mssql) extension by Microsoft
- Connection not yet established (user was in the process of setting up the connection profile)

### 4. What's NOT Done Yet

1. **Connect Cursor to SQL Server** — User needs to complete the MSSQL connection setup:
   - Cmd+Shift+P → "MS SQL: Add Connection"
   - Server: `localhost`, Auth: SQL Login, User: `sa`, Password: `Epicstoicninja11@@`
   - If asked about Trust Server Certificate → Enable/Yes

2. **Execute the SQL scripts** — Run in SSMS or Cursor in this order:
   1. `01_create_schema.sql` (creates DB + tables + Areas data)
   2. `02_import_and_transform.sql` (import clean CSVs — user must either use Import Wizard or update BULK INSERT paths)
   3. `03_stored_procedures.sql` (creates 5 SPs)
   4. `04_views_and_queries.sql` (creates 4 views + runs ad-hoc queries)
   5. `05_indexes.sql` (creates 7 indexes)

3. **CSV Import** — The trickiest step. The clean CSVs need to get into the SQL Server tables. Options:
   - BULK INSERT (need to update file paths in script 02, and files need to be accessible from inside the Docker container — may need `docker cp` to copy CSVs into the container)
   - Python with `pyodbc` or `sqlalchemy` to push DataFrames directly into SQL Server
   - `bcp` command-line utility from inside the container

4. **Power BI Dashboard** — Connect Power BI to the SQL Server, select the views, build visuals. This is a separate session.

## Project File Structure
```
SQL project/
├── data/
│   ├── LAPD_NIBRS_Offenses_Dataset_2024_to_2025_20260328.csv  (raw)
│   ├── LAPD_NIBRS_Victims_Dataset.csv                          (raw)
│   ├── Offenses_Clean.csv                                      (cleaned)
│   └── Victims_Clean.csv                                       (cleaned)
├── scripts/
│   ├── clean_data.py              (Python cleaning — already run)
│   ├── 01_create_schema.sql       (create DB + 3 tables)
│   ├── 02_import_and_transform.sql (import clean CSVs)
│   ├── 03_stored_procedures.sql   (5 stored procedures)
│   ├── 04_views_and_queries.sql   (4 views + 4 queries)
│   └── 05_indexes.sql             (7 indexes)
├── .venv/                         (Python virtual env with pandas/scipy)
└── PROJECT_SUMMARY.md             (this file)
```

## Key Design Decisions Made
1. **Python cleaning over T-SQL cleaning** — User chose to clean in Python (familiar tool) rather than T-SQL staging tables. Stored procedures provide the T-SQL portfolio showcase instead.
2. **No formal FK between Offenses and Victims** — CaseNo isn't unique in either table (many-to-many), so they link via JOIN queries, not a constraint.
3. **Time stored as INT** — Military time (2100 = 9 PM) kept as integer for simple range queries (WHERE TimeOccurred >= 1800).
4. **Yes/No flags stored as BIT** — More efficient than NVARCHAR, easier to SUM for counts.
5. **Areas as a separate dimension table** — 21 rows with Bureau info, normalized out of the main tables.
6. **Mac setup uses Docker + Cursor MSSQL extension** — Equivalent to Windows SSMS setup.
