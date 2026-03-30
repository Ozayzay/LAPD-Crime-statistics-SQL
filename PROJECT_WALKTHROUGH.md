# LAPD Crime Data — Full Project Walkthrough

## Overview

This project builds a complete end-to-end data pipeline using real LAPD crime data from the National Incident-Based Reporting System (NIBRS). It covers data cleaning in Python, database design in SQL Server, T-SQL programming (stored procedures, views, indexes), and a Power BI dashboard.

**Data source:** LA City Open Data Portal — LAPD NIBRS Offenses and Victims datasets (2024–2025)
**Infrastructure:** Docker container running SQL Server 2022, VS Code with MSSQL extension
**Final output:** Power BI Service dashboard with interactive charts and filters

---

## Why This Dataset

The original dataset considered for this project was a healthcare dataset, but it was replaced with LAPD NIBRS data because:

- Real government data updated bi-weekly — not synthetic or manufactured
- Natural variation and skew in the data makes analysis meaningful
- Two naturally joinable tables (Offenses and Victims) via a shared `CaseNo` key
- Rich categorical columns (area, crime type, weapon, demographics) ideal for grouping and filtering
- Date/time fields enable time-series analysis

---

## Project Structure

```
SQL project/
├── data/
│   ├── LAPD_NIBRS_Offenses_Dataset_2024_to_2025.csv   (raw, 248,665 rows)
│   ├── LAPD_NIBRS_Victims_Dataset.csv                  (raw, 231,261 rows)
│   ├── Offenses_Clean.csv                              (cleaned, tab-separated)
│   ├── Victims_Clean.csv                               (cleaned, tab-separated)
│   ├── LAPD_Division.geojson                           (map boundaries)
│   ├── vw_CrimeByArea.csv                              (exported view)
│   ├── vw_MonthlyCrimeSummary.csv                      (exported view)
│   ├── vw_VictimProfile.csv                            (exported view)
│   └── vw_OffenseFull.csv                              (exported view)
├── scripts/
│   ├── clean_data.py                  (Step 1 — Python data cleaning)
│   ├── 01_create_schema.sql           (Step 2 — Database and table creation)
│   ├── 02_import_and_transform.sql    (Step 3 — Load CSVs into SQL Server)
│   ├── 03_stored_procedures.sql       (Step 4 — 5 stored procedures)
│   ├── 04_views_and_queries.sql       (Step 5 — 4 views + ad-hoc queries)
│   ├── 05_indexes.sql                 (Step 6 — Performance indexes)
│   └── export_views.sql               (Step 7 — Export views to CSV)
├── scriptstodo/                       (work in progress, excluded from git)
├── .gitignore
└── PROJECT_WALKTHROUGH.md
```

---

## Infrastructure Setup

### Docker SQL Server

SQL Server 2022 runs inside a Docker container on Mac (Apple Silicon). Docker provides a Linux-based environment that SQL Server supports, avoiding the need for a Windows machine.

```bash
docker run -d \
  --name sql_server \
  -e "ACCEPT_EULA=Y" \
  -e "MSSQL_SA_PASSWORD=your_password" \
  -p 1433:1433 \
  mcr.microsoft.com/mssql/server:2022-latest
```

- Container name: `sql_server`
- Port: `1433` (standard SQL Server port, tunneled from Mac to container)
- Login: `sa` (system administrator)

### VS Code MSSQL Extension

The MSSQL extension connects VS Code directly to the Docker SQL Server. SQL scripts are executed with `Cmd+Shift+E` and results appear in the Query Results panel — no separate SQL client needed.

Connection settings:
- Server: `localhost,1433`
- Authentication: SQL Login
- Username: `sa`
- Trust server certificate: Yes

---

## Step 1 — Data Cleaning (`clean_data.py`)

### Why Python Instead of T-SQL

The raw CSVs had messy inconsistent date formats, mixed types, and Yes/No flags stored as text. Python with pandas is faster to iterate on for data cleaning than T-SQL staging tables, and the cleaned output can be imported directly into the final tables — no intermediate staging needed.

### What the Script Does

**Load raw CSVs as strings:**
```python
offenses = pd.read_csv('...', dtype=str)
victims = pd.read_csv('...', dtype=str)
```
Reading everything as `str` first is equivalent to a SQL staging table — it prevents pandas from misinterpreting numeric-looking fields or crashing on mixed types.

**Strip whitespace:**
```python
offenses = offenses.apply(lambda col: col.str.strip() if col.dtype == 'object' else col)
```
Removes leading/trailing spaces from all text columns that would otherwise cause JOIN mismatches.

**Replace empty strings with NULL:**
```python
offenses.replace('', pd.NA, inplace=True)
```
Empty strings in CSVs become `pd.NA` (pandas null), which saves as an empty field in the CSV and imports as SQL `NULL`.

**Parse dates:**
```python
offenses['Date Rptd'] = pd.to_datetime(offenses['Date Rptd'], format='mixed').dt.date
```
The raw dates came in multiple formats. `format='mixed'` handles this automatically.

**Convert numeric columns:**
```python
offenses['Time OCC'] = pd.to_numeric(offenses['Time OCC'], errors='coerce').astype('Int64')
```
`errors='coerce'` turns unparseable values into NULL rather than crashing. `Int64` (capital I) supports nullable integers, unlike standard `int64`.

**Convert Yes/No flags to 1/0:**
```python
for col in flag_columns:
    offenses[col] = offenses[col].map({'Yes': 1, 'No': 0}).fillna(0).astype(int)
```
BIT columns in SQL Server store 1/0. Converting here means no transformation needed during import.

**Drop duplicates:**
```python
offenses.drop_duplicates(subset=['UniqueNIBRNo'], inplace=True)
victims.drop_duplicates(subset=['UniqueVictimNo'], inplace=True)
```
The raw LAPD data had 2 rows with duplicate primary keys — a source data quality issue. Deduplication ensures the import doesn't violate the PRIMARY KEY constraint.

**Reorder columns to match SQL table:**
```python
offenses = offenses[['UniqueNIBRNo', 'CaseNo', 'DateReported', ...]]
```
BULK INSERT maps CSV columns to table columns by position. The original CSV had `CaseNo` first and `UniqueNIBRNo` second, but the SQL table expected `UniqueNIBRNo` first. Without this reorder, CaseNo values (which repeat) would be loaded into the primary key column, causing duplicate key violations.

**Save as tab-separated UTF-8:**
```python
offenses.to_csv(offenses_out, index=False, encoding='utf-8-sig', sep='\t')
```
Tab-separated avoids quoting issues — some weapon codes like `"06, 08"` contain commas which caused BULK INSERT failures on Linux SQL Server when comma-separated. UTF-8 with BOM (`utf-8-sig`) ensures character encoding is handled correctly.

### Output
- `Offenses_Clean.csv` — 248,663 rows (2 duplicates removed from 248,665)
- `Victims_Clean.csv` — 231,260 rows

---

## Step 2 — Schema Creation (`01_create_schema.sql`)

### Database Creation

```sql
USE master;
GO

IF DB_ID('LAPDCrime') IS NOT NULL
BEGIN
    ALTER DATABASE LAPDCrime SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE LAPDCrime;
END
GO

CREATE DATABASE LAPDCrime;
USE LAPDCrime;
```

- Must be in `master` (the system database) to create or drop other databases
- `SET SINGLE_USER WITH ROLLBACK IMMEDIATE` kicks out any active connections before dropping — prevents "database in use" errors
- The safety check makes the script idempotent (safe to re-run)

### Three-Table Design

**dbo.Areas — Dimension/Lookup Table**
```sql
CREATE TABLE dbo.Areas (
    AreaID      INT             NOT NULL,
    AreaName    NVARCHAR(50)    NOT NULL,
    Bureau      NVARCHAR(50)    NULL,
    CONSTRAINT PK_Areas PRIMARY KEY CLUSTERED (AreaID)
);
```
21 rows representing LAPD's geographic divisions grouped into 4 bureaus: Central, South, Valley, West. Storing division names once here and referencing by `AreaID` in the fact tables is normalization — it eliminates thousands of repeated text values and prevents typos.

**dbo.Offenses — Fact Table**
```sql
CREATE TABLE dbo.Offenses (
    UniqueNIBRNo        NVARCHAR(50)    NOT NULL,  -- PK, unique per offense
    CaseNo              NVARCHAR(20)    NOT NULL,  -- links to Victims (repeats)
    DateReported        DATE            NOT NULL,
    DateOccurred        DATE            NOT NULL,
    TimeOccurred        INT             NULL,       -- military time: 2100 = 9PM
    AreaID              INT             NOT NULL,   -- FK to Areas
    ...
    WeaponUsedCd        NVARCHAR(50)    NULL,       -- widened from 10 to handle multi-weapon codes
    ...
    VictimShot          BIT             NOT NULL DEFAULT 0,
    DomesticViolence    BIT             NOT NULL DEFAULT 0,
    HateCrime           BIT             NOT NULL DEFAULT 0,
    GangRelated         BIT             NOT NULL DEFAULT 0,
    ...
    CONSTRAINT PK_Offenses PRIMARY KEY CLUSTERED (UniqueNIBRNo),
    CONSTRAINT FK_Offenses_Areas FOREIGN KEY (AreaID) REFERENCES dbo.Areas (AreaID)
);
```

Key design decisions:
- `UniqueNIBRNo` is the PK — unique per offense. `CaseNo` repeats (one incident → multiple offenses)
- Time stored as military integer (`INT`) — enables simple range queries like `WHERE TimeOccurred > 1800`
- Boolean flags stored as `BIT` (1/0) — more efficient than text, and `SUM(CAST(col AS INT))` gives instant counts
- `WeaponUsedCd` defined as `NVARCHAR(50)` — the source data contains multi-code values like `"OA, 02, 06, 07"` which exceed 10 characters
- Foreign key to Areas ensures referential integrity — no orphaned area codes

**dbo.Victims — Fact Table**
```sql
CREATE TABLE dbo.Victims (
    UniqueVictimNo      NVARCHAR(50)    NOT NULL,  -- PK
    CaseNo              NVARCHAR(20)    NOT NULL,  -- links to Offenses
    ...
    VictAge             INT             NULL,       -- NULL for Business victims
    VictSex             NVARCHAR(5)     NULL,
    VictDescent         NVARCHAR(50)    NULL,
    VictimType          NVARCHAR(50)    NULL,       -- Person, Business, etc.
    ...
    CONSTRAINT PK_Victims PRIMARY KEY CLUSTERED (UniqueVictimNo),
    CONSTRAINT FK_Victims_Areas FOREIGN KEY (AreaID) REFERENCES dbo.Areas (AreaID)
);
```

Note: there is **no formal foreign key between Offenses and Victims**. `CaseNo` is the link but it's not unique in either table — one case can have multiple offenses AND multiple victims (many-to-many). SQL Server foreign keys require a unique key on one side, so the join is enforced in queries rather than constraints.

### Areas Seed Data

```sql
INSERT INTO dbo.Areas (AreaID, AreaName, Bureau) VALUES
    ( 1, 'Central',    'Central'),
    ( 2, 'Rampart',    'Central'),
    ...
    (21, 'Topanga',    'Valley');
```

21 rows inserted manually since this is a small static lookup table.

---

## Step 3 — Data Import (`02_import_and_transform.sql`)

### Copying CSVs into Docker

Since SQL Server runs inside Docker, it can only read files from within the container's filesystem. Files are copied from the Mac into the container before import:

```bash
docker cp "data/Offenses_Clean.csv" sql_server:/var/opt/mssql/Offenses_Clean.csv
docker cp "data/Victims_Clean.csv" sql_server:/var/opt/mssql/Victims_Clean.csv
```

### BULK INSERT

```sql
BULK INSERT dbo.Offenses
FROM '/var/opt/mssql/Offenses_Clean.csv'
WITH (
    FORMAT          = 'CSV',
    FIRSTROW        = 2,       -- skip header row
    FIELDTERMINATOR = '\t',    -- tab-separated
    ROWTERMINATOR   = '0x0a',  -- Unix line endings (LF only, Linux container)
    TABLOCK,                   -- table-level lock for faster bulk load
    MAXERRORS       = 100
);
```

**Why tab-separated:** The original comma-separated format caused failures because weapon code fields like `"OA, 02, 06, 07"` contain commas. Linux SQL Server doesn't reliably handle quoted fields in BULK INSERT. Switching to tab-separated eliminated the quoting issue entirely.

**Why `0x0a`:** The container runs Linux which uses LF-only line endings. Windows uses CRLF (`\r\n`). Using `0x0a` (LF) matches the actual file format.

### Verification Queries

```sql
SELECT 'Areas' AS TableName, COUNT(*) AS RowCnt FROM dbo.Areas
UNION ALL
SELECT 'Offenses', COUNT(*) FROM dbo.Offenses
UNION ALL
SELECT 'Victims',  COUNT(*) FROM dbo.Victims;
```

Expected results:
- Areas: 21
- Offenses: 248,663
- Victims: 231,260

---

## Step 4 — Stored Procedures (`03_stored_procedures.sql`)

Five stored procedures demonstrate core T-SQL programming concepts.

### Procedure 1: `usp_GetCrimeSummaryByDateRange`

```sql
CREATE PROCEDURE dbo.usp_GetCrimeSummaryByDateRange
    @StartDate  DATE,
    @EndDate    DATE
AS
BEGIN
    SET NOCOUNT ON;

    IF @StartDate > @EndDate
    BEGIN
        RAISERROR('StartDate cannot be after EndDate.', 16, 1);
        RETURN;
    END

    -- Overall summary
    SELECT
        COUNT(*)                                    AS TotalOffenses,
        COUNT(DISTINCT o.CaseNo)                    AS TotalIncidents,
        SUM(CAST(o.DomesticViolence AS INT))        AS DomesticViolenceCount,
        SUM(CAST(o.GangRelated AS INT))             AS GangRelatedCount,
        SUM(CAST(o.VictimShot AS INT))              AS VictimShotCount,
        COUNT(DISTINCT o.AreaID)                    AS AreasAffected
    FROM dbo.Offenses o
    WHERE o.DateOccurred BETWEEN @StartDate AND @EndDate;

    -- Breakdown by area
    SELECT
        a.AreaName, a.Bureau,
        COUNT(*)                                    AS Offenses,
        SUM(CAST(o.DomesticViolence AS INT))        AS DomesticViolence,
        SUM(CAST(o.GangRelated AS INT))             AS GangRelated,
        SUM(CAST(o.VictimShot AS INT))              AS Shootings
    FROM dbo.Offenses o
    INNER JOIN dbo.Areas a ON a.AreaID = o.AreaID
    WHERE o.DateOccurred BETWEEN @StartDate AND @EndDate
    GROUP BY a.AreaName, a.Bureau
    ORDER BY Offenses DESC;
END
```

**Concepts demonstrated:** Parameters, input validation with `RAISERROR`, `SET NOCOUNT ON`, aggregation, `INNER JOIN`, `GROUP BY`, `CAST` for BIT columns, multiple result sets.

**Usage:**
```sql
EXEC dbo.usp_GetCrimeSummaryByDateRange '2024-01-01', '2024-12-31';
```

---

### Procedure 2: `usp_GetTopOffensesByArea`

```sql
CREATE PROCEDURE dbo.usp_GetTopOffensesByArea
    @AreaName   NVARCHAR(50),
    @TopN       INT = 10        -- default parameter
AS
BEGIN
    SET NOCOUNT ON;

    ;WITH RankedOffenses AS (
        SELECT
            o.NIBRDescription,
            COUNT(*) AS OffenseCount,
            ROW_NUMBER() OVER (ORDER BY COUNT(*) DESC) AS Rank
        FROM dbo.Offenses o
        INNER JOIN dbo.Areas a ON a.AreaID = o.AreaID
        WHERE a.AreaName = @AreaName
        GROUP BY o.NIBRDescription
    )
    SELECT NIBRDescription, OffenseCount, Rank
    FROM RankedOffenses
    WHERE Rank <= @TopN;
END
```

**Concepts demonstrated:** Default parameter values, CTE (Common Table Expression), `ROW_NUMBER()` window function for ranking, filtering on the CTE result.

**Usage:**
```sql
EXEC dbo.usp_GetTopOffensesByArea 'Hollywood', 10;
```

---

### Procedure 3: `usp_GetVictimDemographics`

Returns 3 result sets — age group breakdown, gender breakdown, and ethnicity breakdown for victims of a specified crime type.

**Concepts demonstrated:** Multiple result sets from one procedure, `CASE` statements for bucketing age into groups (Child/Teen/Young Adult/Adult/Senior), multi-table JOINs across Offenses→Victims, filtering on `VictimType`.

**Usage:**
```sql
EXEC dbo.usp_GetVictimDemographics 'Person';
```

---

### Procedure 4: `usp_CompareCrimeAcrossPeriods`

```sql
CREATE PROCEDURE dbo.usp_CompareCrimeAcrossPeriods
    @Period1Start DATE, @Period1End DATE,
    @Period2Start DATE, @Period2End DATE
AS
BEGIN
    ;WITH Period1 AS (
        SELECT COUNT(*) AS Offenses, COUNT(DISTINCT CaseNo) AS Incidents,
               SUM(CAST(VictimShot AS INT)) AS Shootings,
               SUM(CAST(DomesticViolence AS INT)) AS DV
        FROM dbo.Offenses
        WHERE DateOccurred BETWEEN @Period1Start AND @Period1End
    ),
    Period2 AS (
        SELECT COUNT(*) AS Offenses, COUNT(DISTINCT CaseNo) AS Incidents,
               SUM(CAST(VictimShot AS INT)) AS Shootings,
               SUM(CAST(DomesticViolence AS INT)) AS DV
        FROM dbo.Offenses
        WHERE DateOccurred BETWEEN @Period2Start AND @Period2End
    )
    SELECT 'Period 1' AS Period, p1.Offenses, p1.Incidents, p1.Shootings, p1.DV
    FROM Period1 p1
    UNION ALL
    SELECT 'Period 2', p2.Offenses, p2.Incidents, p2.Shootings, p2.DV
    FROM Period2 p2;
    ...
END
```

**Concepts demonstrated:** Multiple CTEs, `UNION ALL` to combine results, percentage change calculation, `COALESCE` to handle NULLs in math, period-over-period comparison pattern.

**Usage:**
```sql
EXEC dbo.usp_CompareCrimeAcrossPeriods '2024-01-01', '2024-06-30', '2024-07-01', '2024-12-31';
```

---

### Procedure 5: `usp_UpsertOffense`

```sql
CREATE PROCEDURE dbo.usp_UpsertOffense
    @UniqueNIBRNo   NVARCHAR(50),
    @CaseNo         NVARCHAR(20),
    ...
    @Action         NVARCHAR(10) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS (SELECT 1 FROM dbo.Offenses WHERE UniqueNIBRNo = @UniqueNIBRNo)
        BEGIN
            UPDATE dbo.Offenses SET CaseNo = @CaseNo, ... WHERE UniqueNIBRNo = @UniqueNIBRNo;
            SET @Action = 'UPDATED';
        END
        ELSE
        BEGIN
            INSERT INTO dbo.Offenses (UniqueNIBRNo, CaseNo, ...) VALUES (@UniqueNIBRNo, @CaseNo, ...);
            SET @Action = 'INSERTED';
        END

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
```

**Concepts demonstrated:** UPSERT pattern (Insert or Update), `OUTPUT` parameters, `BEGIN TRANSACTION / COMMIT / ROLLBACK`, `TRY/CATCH` error handling, `IF EXISTS` pattern.

---

## Step 5 — Views and Queries (`04_views_and_queries.sql`)

Four views designed specifically as Power BI data sources — pre-computed joins and derived columns so Power BI reads clean, ready-to-use data.

### View 1: `vw_OffenseFull`

```sql
CREATE VIEW dbo.vw_OffenseFull AS
SELECT
    o.UniqueNIBRNo, o.CaseNo, o.DateReported, o.DateOccurred, o.TimeOccurred,
    YEAR(o.DateOccurred)                AS OccurredYear,
    MONTH(o.DateOccurred)               AS OccurredMonth,
    FORMAT(o.DateOccurred, 'yyyy-MM')   AS YearMonth,
    DATENAME(WEEKDAY, o.DateOccurred)   AS DayOfWeek,
    CASE
        WHEN o.TimeOccurred < 600   THEN 'Night (12am-6am)'
        WHEN o.TimeOccurred < 1200  THEN 'Morning (6am-12pm)'
        WHEN o.TimeOccurred < 1800  THEN 'Afternoon (12pm-6pm)'
        ELSE                             'Evening (6pm-12am)'
    END AS TimeOfDay,
    a.AreaName, a.Bureau,
    o.NIBRDescription, o.CrimeAgainst, o.WeaponDesc,
    o.VictimShot, o.DomesticViolence, o.HateCrime, o.GangRelated, ...
FROM dbo.Offenses o
INNER JOIN dbo.Areas a ON a.AreaID = o.AreaID;
```

The main fact table for Power BI. 248,663 rows with all offense detail plus pre-computed derived columns: `YearMonth`, `DayOfWeek`, `TimeOfDay` bucket. Power BI doesn't need to do any transformation — everything is ready to use.

---

### View 2: `vw_MonthlyCrimeSummary`

```sql
CREATE VIEW dbo.vw_MonthlyCrimeSummary AS
SELECT
    YEAR(o.DateOccurred)                AS OccurredYear,
    MONTH(o.DateOccurred)               AS OccurredMonth,
    FORMAT(o.DateOccurred, 'yyyy-MM')   AS YearMonth,
    COUNT(*)                            AS TotalOffenses,
    COUNT(DISTINCT o.CaseNo)            AS TotalIncidents,
    SUM(CAST(o.VictimShot AS INT))      AS Shootings,
    SUM(CAST(o.DomesticViolence AS INT)) AS DomesticViolence,
    SUM(CAST(o.GangRelated AS INT))     AS GangRelated,
    SUM(CAST(o.HateCrime AS INT))       AS HateCrimes,
    SUM(COUNT(*)) OVER (
        ORDER BY YEAR(o.DateOccurred), MONTH(o.DateOccurred)
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                   AS CumulativeOffenses
FROM dbo.Offenses o
WHERE YEAR(o.DateOccurred) IN (2024, 2025)
GROUP BY YEAR(o.DateOccurred), MONTH(o.DateOccurred), FORMAT(o.DateOccurred, 'yyyy-MM');
```

Pre-aggregated to 24 rows (one per month). The `CumulativeOffenses` column uses a window function (`SUM() OVER`) to compute a running total — the total offenses accumulated from the first month through each point in time. The `WHERE` clause filters out historical data quality outliers (dates back to 1920 in the source data).

---

### View 3: `vw_CrimeByArea`

```sql
CREATE VIEW dbo.vw_CrimeByArea AS
SELECT
    a.AreaID, a.AreaName, a.Bureau,
    COUNT(*)                            AS TotalOffenses,
    COUNT(DISTINCT o.CaseNo)            AS TotalIncidents,
    SUM(CAST(o.VictimShot AS INT))      AS Shootings,
    SUM(CAST(o.DomesticViolence AS INT)) AS DomesticViolence,
    SUM(CAST(o.GangRelated AS INT))     AS GangRelated,
    SUM(CAST(o.HateCrime AS INT))       AS HateCrimes,
    SUM(CASE WHEN o.CrimeAgainst = 'Person'   THEN 1 ELSE 0 END) AS CrimesAgainstPersons,
    SUM(CASE WHEN o.CrimeAgainst = 'Property' THEN 1 ELSE 0 END) AS CrimesAgainstProperty,
    SUM(CASE WHEN o.CrimeAgainst = 'Society'  THEN 1 ELSE 0 END) AS CrimesAgainstSociety
FROM dbo.Offenses o
INNER JOIN dbo.Areas a ON a.AreaID = o.AreaID
GROUP BY a.AreaID, a.AreaName, a.Bureau;
```

21 rows — one per LAPD division. Aggregated crime statistics per area including the Person/Property/Society breakdown using conditional `SUM(CASE WHEN ...)` — a common pattern for pivoting category counts into columns.

---

### View 4: `vw_VictimProfile`

```sql
CREATE VIEW dbo.vw_VictimProfile AS
SELECT
    v.UniqueVictimNo, v.CaseNo,
    CASE
        WHEN v.VictAge < 18  THEN 'Minor (Under 18)'
        WHEN v.VictAge < 30  THEN 'Young Adult (18-29)'
        WHEN v.VictAge < 45  THEN 'Adult (30-44)'
        WHEN v.VictAge < 60  THEN 'Middle Age (45-59)'
        ELSE                      'Senior (60+)'
    END AS AgeGroup,
    v.VictSex, v.VictDescent, v.VictimType,
    o.NIBRDescription, o.CrimeAgainst,
    a.AreaName, a.Bureau, ...
FROM dbo.Victims v
INNER JOIN dbo.Offenses o ON o.CaseNo = v.CaseNo
INNER JOIN dbo.Areas a    ON a.AreaID = v.AreaID
WHERE v.VictimType = 'Person';
```

Victim demographics joined to offense and area information. Filtered to `VictimType = 'Person'` only — business victims have NULL age/sex/descent and would skew demographic analysis. Age is bucketed into 5 groups using `CASE` for easy filtering in Power BI.

---

### Ad-Hoc Queries

Four standalone queries included for quick analysis:

1. **Crime by time of day** — Night/Morning/Afternoon/Evening breakdown with counts and percentages
2. **Top 10 weapons** — Most common weapons used
3. **Case status breakdown** — Investigation Continued / Arrest / Cleared Other with percentage of total using `SUM(COUNT(*)) OVER ()`
4. **Bureau-level rollup** — Central / South / Valley / West aggregated stats

---

## Step 6 — Indexes (`05_indexes.sql`)

Seven non-clustered covering indexes designed around the query patterns in the stored procedures and views.

### What Indexes Do

Without indexes, every query scans all 248,663 rows to find matches. An index is like the index at the back of a textbook — SQL Server jumps directly to relevant rows instead of reading everything.

### Offenses Table Indexes

```sql
-- Most frequently filtered column
CREATE NONCLUSTERED INDEX IX_Offenses_DateOccurred
ON dbo.Offenses (DateOccurred)
INCLUDE (CaseNo, AreaID, DomesticViolence, GangRelated, VictimShot);

-- JOIN key to Victims table
CREATE NONCLUSTERED INDEX IX_Offenses_CaseNo
ON dbo.Offenses (CaseNo)
INCLUDE (DateOccurred, NIBRDescription, CrimeAgainst);

-- GROUP BY column in area queries
CREATE NONCLUSTERED INDEX IX_Offenses_AreaID
ON dbo.Offenses (AreaID)
INCLUDE (DateOccurred, CrimeAgainst, DomesticViolence);

-- Filter column for crime type queries
CREATE NONCLUSTERED INDEX IX_Offenses_CrimeAgainst
ON dbo.Offenses (CrimeAgainst)
INCLUDE (DateOccurred, AreaID);
```

### Victims Table Indexes

```sql
-- JOIN key to Offenses
CREATE NONCLUSTERED INDEX IX_Victims_CaseNo
ON dbo.Victims (CaseNo)
INCLUDE (VictAge, VictSex, VictDescent, VictimType);

-- Geographic queries
CREATE NONCLUSTERED INDEX IX_Victims_AreaID
ON dbo.Victims (AreaID)
INCLUDE (VictAge, VictSex, VictimType);

-- Filter Person vs Business victims
CREATE NONCLUSTERED INDEX IX_Victims_VictimType
ON dbo.Victims (VictimType)
INCLUDE (VictAge, VictSex, VictDescent, CaseNo);
```

### Design Decisions

- **Selective indexing:** Only columns that appear in `WHERE`, `JOIN ON`, or `GROUP BY` clauses. Over-indexing slows down inserts and wastes storage.
- **Covering indexes:** The `INCLUDE` columns store additional data in the index so SQL Server doesn't need to look up the main table after finding the index entry. This eliminates secondary lookups ("key lookups") for typical query patterns.
- **Not indexed:** Low-selectivity columns like BIT flags (`DomesticViolence`, `GangRelated`) are not indexed — too many matching rows makes the index useless for filtering.

---

## Step 7 — Power BI Dashboard

### Why CSV Export Instead of Direct Connection

Power BI Service (browser) runs on Microsoft's cloud servers. The SQL Server database lives on `localhost` inside a Docker container — unreachable from the internet. The Power BI Gateway software that bridges this gap is Windows-only and not available on Mac.

Solution: export each view's results to CSV, upload to Power BI Service. The dashboard looks identical to a live-connected dashboard. In a production environment with a cloud-hosted SQL Server, Power BI would connect directly.

### Exporting Views

```sql
USE LAPDCrime;
SELECT * FROM dbo.vw_CrimeByArea;        -- 21 rows
SELECT * FROM dbo.vw_MonthlyCrimeSummary; -- 24 rows (2024-2025 only)
SELECT * FROM dbo.vw_VictimProfile;       -- 231,260 rows
SELECT * FROM dbo.vw_OffenseFull;         -- 248,663 rows
```

Each query result exported via the VS Code MSSQL extension's save button.

### Data Model in Power BI

Four tables loaded. Relationships:
- `vw_CrimeByArea (AreaName)` → `vw_OffenseFull (AreaName)` — 1 to many
- `vw_CrimeByArea (AreaName)` → `vw_VictimProfile (AreaName)` — 1 to many
- `vw_OffenseFull (CaseNo)` → `vw_VictimProfile (CaseNo)` — many to many
- `vw_MonthlyCrimeSummary` — standalone, no relationships (pre-aggregated, self-contained)

### Dashboard Visuals Built

| Visual | Data Source | Fields | Insight |
|---|---|---|---|
| KPI Cards | vw_CrimeByArea | TotalOffenses, Shootings, HateCrimes | Summary stats at a glance |
| Bar chart | vw_CrimeByArea | AreaName × TotalIncidents | Crime ranking by division |
| Line chart | vw_MonthlyCrimeSummary | YearMonth × TotalIncidents | Crime trend over time |
| Stacked bar | vw_OffenseFull + vw_VictimProfile | TimeOfDay × Count, by VictSex | Crime timing by victim sex |
| Bar chart | vw_OffenseFull | DayOfWeek × Count | Which day has most crime |

---

## Key Concepts Demonstrated

| Concept | Where Used |
|---|---|
| Database normalization | Areas dimension table, FK constraints |
| BIT columns vs text flags | 8 boolean columns in Offenses/Victims |
| BULK INSERT | Script 02 — loading 480K rows |
| Stored procedures with parameters | All 5 procedures in Script 03 |
| Input validation / RAISERROR | usp_GetCrimeSummaryByDateRange |
| CTEs | usp_GetTopOffensesByArea, usp_CompareCrimeAcrossPeriods |
| Window functions (ROW_NUMBER, SUM OVER) | Ranking procedure, cumulative sum view |
| UPSERT pattern | usp_UpsertOffense |
| TRY/CATCH transactions | usp_UpsertOffense |
| Views for BI layer | All 4 views in Script 04 |
| Conditional aggregation (SUM CASE WHEN) | vw_CrimeByArea |
| Covering indexes | All 7 indexes in Script 05 |
| Data cleaning pipeline | clean_data.py |
| Python → SQL handoff | Tab-separated CSV, column reordering |

---

## Challenges Encountered and Resolved

| Problem | Root Cause | Fix |
|---|---|---|
| BULK INSERT encoding errors | WeaponUsedCd values like `"OA, 02, 06, 07"` (15 chars) exceeded NVARCHAR(10) | Widened column to NVARCHAR(50) |
| BULK INSERT field parsing errors | Comma-separated CSV had quoted fields with commas inside — Linux SQL Server doesn't handle reliably | Switched to tab-separated output in Python |
| Duplicate key violations on import | CSV column order (CaseNo first) didn't match table column order (UniqueNIBRNo first) — BULK INSERT loads by position | Explicitly reordered DataFrame columns in clean_data.py before saving |
| 2 duplicate primary keys | Source LAPD data had 2 rows with identical UniqueNIBRNo | Added drop_duplicates() in clean_data.py |
| SUM on BIT columns | SQL Server doesn't allow SUM() directly on BIT type | Wrapped with CAST: SUM(CAST(col AS INT)) |
| Historical outlier dates in views | LAPD source data has some records dated back to 1920 — data quality issue | Added WHERE YEAR(DateOccurred) IN (2024, 2025) to vw_MonthlyCrimeSummary |
| Power BI line chart flat at 200K | Cross-table relationship caused sum to evaluate across all months | Removed relationship from vw_MonthlyCrimeSummary — it's self-contained |
