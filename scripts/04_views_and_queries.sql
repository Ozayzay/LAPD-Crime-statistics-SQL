USE LAPDCrime;
GO


-- ── vw_OffenseFull ────────────────────────────────────────────

IF OBJECT_ID('dbo.vw_OffenseFull', 'V') IS NOT NULL
    DROP VIEW dbo.vw_OffenseFull;
GO

CREATE VIEW dbo.vw_OffenseFull
AS
SELECT
    o.UniqueNIBRNo,
    o.CaseNo,
    o.DateReported,
    o.DateOccurred,
    o.TimeOccurred,

    YEAR(o.DateOccurred)                 AS OccurredYear,
    MONTH(o.DateOccurred)                AS OccurredMonth,
    FORMAT(o.DateOccurred, 'yyyy-MM')    AS YearMonth,
    DATENAME(WEEKDAY, o.DateOccurred)    AS DayOfWeek,

    CASE
        WHEN o.TimeOccurred < 600   THEN 'Night (12am-6am)'
        WHEN o.TimeOccurred < 1200  THEN 'Morning (6am-12pm)'
        WHEN o.TimeOccurred < 1800  THEN 'Afternoon (12pm-6pm)'
        ELSE                             'Evening (6pm-12am)'
    END AS TimeOfDay,

    a.AreaID,
    a.AreaName,
    a.Bureau,

    o.RptDistNo,
    o.TotalOffenseCount,
    o.CrimeGroup,
    o.NIBRCode,
    o.NIBRDescription,
    o.CrimeAgainst,
    o.PremiseCd,
    o.PremiseDesc,
    o.WeaponUsedCd,
    o.WeaponDesc,
    o.StatusCd,
    o.StatusDesc,
    o.TotalVictimCount,
    o.VictimShot,
    o.DomesticViolence,
    o.HateCrime,
    o.GangRelated,
    o.TransitRelated,
    o.HomelessVictim,
    o.HomelessSuspect,
    o.HomelessArrestee

FROM dbo.Offenses o
INNER JOIN dbo.Areas a ON a.AreaID = o.AreaID;
GO


-- ── vw_MonthlyCrimeSummary ────────────────────────────────────

IF OBJECT_ID('dbo.vw_MonthlyCrimeSummary', 'V') IS NOT NULL
    DROP VIEW dbo.vw_MonthlyCrimeSummary;
GO

CREATE VIEW dbo.vw_MonthlyCrimeSummary
AS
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
GROUP BY
    YEAR(o.DateOccurred),
    MONTH(o.DateOccurred),
    FORMAT(o.DateOccurred, 'yyyy-MM');
GO


-- ── vw_CrimeByArea ────────────────────────────────────────────

IF OBJECT_ID('dbo.vw_CrimeByArea', 'V') IS NOT NULL
    DROP VIEW dbo.vw_CrimeByArea;
GO

CREATE VIEW dbo.vw_CrimeByArea
AS
SELECT
    a.AreaID,
    a.AreaName,
    a.Bureau,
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
GO


-- ── vw_VictimProfile ─────────────────────────────────────────
-- Person victims only — Business victims have no age/sex/descent data

IF OBJECT_ID('dbo.vw_VictimProfile', 'V') IS NOT NULL
    DROP VIEW dbo.vw_VictimProfile;
GO

CREATE VIEW dbo.vw_VictimProfile
AS
SELECT
    v.UniqueVictimNo,
    v.CaseNo,
    v.DateOccurred,
    v.VictAge,
    v.VictSex,
    v.VictDescent,
    v.VictimType,
    v.VictimShot,

    CASE
        WHEN v.VictAge < 18  THEN 'Minor (0-17)'
        WHEN v.VictAge < 30  THEN 'Young Adult (18-29)'
        WHEN v.VictAge < 45  THEN 'Adult (30-44)'
        WHEN v.VictAge < 60  THEN 'Middle Age (45-59)'
        WHEN v.VictAge >= 60 THEN 'Senior (60+)'
    END AS AgeGroup,

    a.AreaName,
    a.Bureau,

    o.NIBRCode,
    o.NIBRDescription,
    o.CrimeAgainst,
    o.PremiseDesc,
    o.WeaponDesc,
    o.StatusDesc

FROM dbo.Victims v
INNER JOIN dbo.Areas a   ON a.AreaID = v.AreaID
INNER JOIN dbo.Offenses o ON o.CaseNo = v.CaseNo
WHERE v.VictimType = 'Person';
GO


-- ── Ad-hoc queries ────────────────────────────────────────────

SELECT
    CASE
        WHEN TimeOccurred < 600   THEN 'Night (12am-6am)'
        WHEN TimeOccurred < 1200  THEN 'Morning (6am-12pm)'
        WHEN TimeOccurred < 1800  THEN 'Afternoon (12pm-6pm)'
        ELSE                           'Evening (6pm-12am)'
    END AS TimeOfDay,
    CrimeAgainst,
    COUNT(*) AS OffenseCount
FROM dbo.Offenses
WHERE TimeOccurred IS NOT NULL
GROUP BY
    CASE
        WHEN TimeOccurred < 600   THEN 'Night (12am-6am)'
        WHEN TimeOccurred < 1200  THEN 'Morning (6am-12pm)'
        WHEN TimeOccurred < 1800  THEN 'Afternoon (12pm-6pm)'
        ELSE                           'Evening (6pm-12am)'
    END,
    CrimeAgainst
ORDER BY OffenseCount DESC;
GO

SELECT TOP 10
    WeaponDesc,
    COUNT(*) AS TimesUsed
FROM dbo.Offenses
WHERE WeaponDesc IS NOT NULL
GROUP BY WeaponDesc
ORDER BY TimesUsed DESC;
GO

SELECT
    StatusDesc,
    COUNT(*) AS OffenseCount,
    CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5,2)) AS Pct
FROM dbo.Offenses
GROUP BY StatusDesc
ORDER BY OffenseCount DESC;
GO

SELECT
    a.Bureau,
    COUNT(*)                             AS TotalOffenses,
    SUM(CAST(o.VictimShot AS INT))       AS Shootings,
    SUM(CAST(o.DomesticViolence AS INT)) AS DV,
    SUM(CAST(o.GangRelated AS INT))      AS GangRelated,
    COUNT(DISTINCT a.AreaName)           AS Divisions
FROM dbo.Offenses o
INNER JOIN dbo.Areas a ON a.AreaID = o.AreaID
GROUP BY a.Bureau
ORDER BY TotalOffenses DESC;
GO
