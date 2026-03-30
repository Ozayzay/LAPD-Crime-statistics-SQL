-- Prerequisite: run clean_data.py first to generate Offenses_Clean.csv and Victims_Clean.csv

USE LAPDCrime;
GO


-- ── BULK INSERT ───────────────────────────────────────────────

BULK INSERT dbo.Offenses
FROM '/var/opt/mssql/Offenses_Clean.csv'
WITH (
    FORMAT          = 'CSV',
    FIRSTROW        = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR   = '0x0a',
    TABLOCK,
    MAXERRORS       = 100
);
GO

BULK INSERT dbo.Victims
FROM '/var/opt/mssql/Victims_Clean.csv'
WITH (
    FORMAT          = 'CSV',
    FIRSTROW        = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR   = '0x0a',
    TABLOCK,
    MAXERRORS       = 100
);
GO


-- ── Row counts ────────────────────────────────────────────────
-- Offenses ~248,665 | Victims ~231,261 | Areas = 21

SELECT 'Areas'    AS TableName, COUNT(*) AS RowCnt FROM dbo.Areas
UNION ALL
SELECT 'Offenses',              COUNT(*)             FROM dbo.Offenses
UNION ALL
SELECT 'Victims',               COUNT(*)             FROM dbo.Victims;
GO


-- ── Spot checks ───────────────────────────────────────────────

SELECT TOP 10
    UniqueNIBRNo,
    CaseNo,
    DateOccurred,
    TimeOccurred,
    AreaID,
    NIBRDescription,
    CrimeAgainst,
    StatusDesc,
    DomesticViolence,
    GangRelated
FROM dbo.Offenses
ORDER BY DateOccurred DESC;
GO

SELECT TOP 10
    UniqueVictimNo,
    CaseNo,
    DateOccurred,
    VictAge,
    VictSex,
    VictDescent,
    VictimType,
    StatusDesc
FROM dbo.Victims
WHERE VictimType = 'Person'
ORDER BY DateOccurred DESC;
GO

SELECT TOP 10
    o.CaseNo,
    o.NIBRDescription,
    o.CrimeAgainst,
    a.AreaName,
    a.Bureau,
    v.VictAge,
    v.VictSex,
    v.VictDescent
FROM dbo.Offenses o
INNER JOIN dbo.Areas a   ON a.AreaID = o.AreaID
INNER JOIN dbo.Victims v ON v.CaseNo = o.CaseNo
WHERE v.VictimType = 'Person'
ORDER BY o.DateOccurred DESC;
GO

SELECT 'Distinct CrimeAgainst' AS Category, COUNT(DISTINCT CrimeAgainst) AS Cnt FROM dbo.Offenses
UNION ALL
SELECT 'Distinct VictimType',               COUNT(DISTINCT VictimType)        FROM dbo.Victims
UNION ALL
SELECT 'Distinct VictDescent',              COUNT(DISTINCT VictDescent)       FROM dbo.Victims
UNION ALL
SELECT 'Distinct AreaID (Offenses)',         COUNT(DISTINCT AreaID)            FROM dbo.Offenses;
GO

PRINT '>> Import complete. Data verified.';
GO
