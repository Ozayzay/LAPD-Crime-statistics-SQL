-- ============================================================
-- export_views.sql
-- Run each query below ONE AT A TIME and export the results
-- to CSV using the save button in the Query Results panel.
--
-- Save each file to the data/ folder with these names:
--   vw_CrimeByArea.csv
--   vw_MonthlyCrimeSummary.csv
--   vw_VictimProfile.csv
--   vw_OffenseFull.csv
-- ============================================================

USE LAPDCrime;
GO

-- 1. Crime by area — feeds the map and bar charts
SELECT * FROM dbo.vw_CrimeByArea;
GO

-- 2. Monthly crime summary — feeds the line chart
SELECT * FROM dbo.vw_MonthlyCrimeSummary;
GO

-- 3. Victim profile — feeds demographic breakdowns
SELECT * FROM dbo.vw_VictimProfile;
GO

-- 4. Full offense detail — feeds detailed tables and filters
SELECT * FROM dbo.vw_OffenseFull;
GO
