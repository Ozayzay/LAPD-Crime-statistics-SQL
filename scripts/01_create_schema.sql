USE master;
GO

IF DB_ID('LAPDCrime') IS NOT NULL
BEGIN
    ALTER DATABASE LAPDCrime SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE LAPDCrime;
END
GO

CREATE DATABASE LAPDCrime;
GO

USE LAPDCrime;
GO


-- ── Areas ─────────────────────────────────────────────────────

CREATE TABLE dbo.Areas (
    AreaID      INT             NOT NULL,
    AreaName    NVARCHAR(50)    NOT NULL,
    Bureau      NVARCHAR(50)    NULL,

    CONSTRAINT PK_Areas PRIMARY KEY CLUSTERED (AreaID)
);
GO


-- ── Offenses ──────────────────────────────────────────────────
-- UniqueNIBRNo is the PK; CaseNo can repeat (one incident → multiple offenses)

CREATE TABLE dbo.Offenses (
    UniqueNIBRNo        NVARCHAR(50)    NOT NULL,
    CaseNo              NVARCHAR(20)    NOT NULL,
    DateReported        DATE            NOT NULL,
    DateOccurred        DATE            NOT NULL,
    TimeOccurred        INT             NULL,
    AreaID              INT             NOT NULL,
    RptDistNo           NVARCHAR(10)    NULL,
    TotalOffenseCount   INT             NULL,
    CrimeGroup          NVARCHAR(5)     NULL,
    NIBRCode            NVARCHAR(10)    NULL,
    NIBRDescription     NVARCHAR(500)   NULL,
    CrimeAgainst        NVARCHAR(50)    NULL,
    PremiseCd           NVARCHAR(10)    NULL,
    PremiseDesc         NVARCHAR(200)   NULL,
    -- NVARCHAR(50) — source has multi-code values like "OA, 02, 06, 07"
    WeaponUsedCd        NVARCHAR(50)    NULL,
    WeaponDesc          NVARCHAR(200)   NULL,
    StatusCd            NVARCHAR(10)    NULL,
    StatusDesc          NVARCHAR(100)   NULL,
    TotalVictimCount    INT             NULL,
    VictimShot          BIT             NOT NULL DEFAULT 0,
    DomesticViolence    BIT             NOT NULL DEFAULT 0,
    HateCrime           BIT             NOT NULL DEFAULT 0,
    GangRelated         BIT             NOT NULL DEFAULT 0,
    TransitRelated      BIT             NOT NULL DEFAULT 0,
    HomelessVictim      BIT             NOT NULL DEFAULT 0,
    HomelessSuspect     BIT             NOT NULL DEFAULT 0,
    HomelessArrestee    BIT             NOT NULL DEFAULT 0,

    CONSTRAINT PK_Offenses PRIMARY KEY CLUSTERED (UniqueNIBRNo),
    CONSTRAINT FK_Offenses_Areas FOREIGN KEY (AreaID)
        REFERENCES dbo.Areas (AreaID)
);
GO


-- ── Victims ───────────────────────────────────────────────────

CREATE TABLE dbo.Victims (
    UniqueVictimNo      NVARCHAR(50)    NOT NULL,
    CaseNo              NVARCHAR(20)    NOT NULL,
    DateReported        DATE            NOT NULL,
    DateOccurred        DATE            NOT NULL,
    TimeOccurred        INT             NULL,
    AreaID              INT             NOT NULL,
    RptDistNo           NVARCHAR(10)    NULL,
    TotalVictimCount    INT             NULL,
    VictAge             INT             NULL,
    VictSex             NVARCHAR(5)     NULL,
    VictDescent         NVARCHAR(50)    NULL,
    VictimType          NVARCHAR(50)    NULL,
    VictimShot          BIT             NOT NULL DEFAULT 0,
    StatusCd            NVARCHAR(10)    NULL,
    StatusDesc          NVARCHAR(100)   NULL,

    CONSTRAINT PK_Victims PRIMARY KEY CLUSTERED (UniqueVictimNo),
    CONSTRAINT FK_Victims_Areas FOREIGN KEY (AreaID)
        REFERENCES dbo.Areas (AreaID)
);
GO


-- ── Seed Areas ────────────────────────────────────────────────

INSERT INTO dbo.Areas (AreaID, AreaName, Bureau) VALUES
    ( 1, 'Central',       'Central'),
    ( 2, 'Rampart',       'Central'),
    ( 3, 'Southwest',     'South'),
    ( 4, 'Hollenbeck',    'Central'),
    ( 5, 'Harbor',        'South'),
    ( 6, 'Hollywood',     'West'),
    ( 7, 'Wilshire',      'West'),
    ( 8, 'West LA',       'West'),
    ( 9, 'Van Nuys',      'Valley'),
    (10, 'West Valley',   'Valley'),
    (11, 'Northeast',     'Central'),
    (12, '77th Street',   'South'),
    (13, 'Newton',        'Central'),
    (14, 'Pacific',       'West'),
    (15, 'N Hollywood',   'Valley'),
    (16, 'Foothill',      'Valley'),
    (17, 'Devonshire',    'Valley'),
    (18, 'Southeast',     'South'),
    (19, 'Mission',       'Valley'),
    (20, 'Olympic',       'Central'),
    (21, 'Topanga',       'Valley');
GO

PRINT '>> Schema created: Areas (21 rows), Offenses, Victims';
GO
