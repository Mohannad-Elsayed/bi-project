-- ============================================================================
-- Build.sql -- Business Intelligence Final Project, Team 22, Education
-- Primary-School Bullying Exposure and Safe-School Intervention Targeting
-- PIRLS 2021 Egypt, Grade 4. Database: bi-project-v2 (localhost\MSSQLSERVER01)
-- ----------------------------------------------------------------------------
-- Coversheet item 3: SQL Server & Data Modeling (3 marks)
--   Evidence: star schema -- one fact table, four dimension tables,
--   four foreign keys, relationships explained in Section 8 below.
-- Coversheet item 8: Final Documentation & Deliverables (1 mark)
--   This file is the SQL scripts deliverable. It is commented section by
--   section so it can be navigated live in the discussion.
-- Connected workflow (coversheet general note):
--   original .sav datasets -> sav-to-csv.py -> SSIS ETL -> this script
--   -> Power BI dashboard -> ML notebook (fact-v2.csv export).
-- ----------------------------------------------------------------------------
-- HOW TO RUN / RERUN
--   1. If this script has run since the last SSIS run, run
--      Reset_Before_SSIS.sql first (SSIS expects Dim_School.IDSCHOOL
--      NVARCHAR; this script rebuilds it VARCHAR, and SSIS validation
--      fails on the unicode mismatch without the reset).
--      Then run the SSIS package. It loads Fact_StudentWellbeing_Raw
--      (7,326 rows) and the audit tables into bi-project-v2.
--   2. Run this whole script in SSMS. Section 0 destroys and recreates
--      the whole database for a clean rerun, preserving only the SSIS
--      output (Raw + audit tables) through tempdb, then Sections 1-9
--      rebuild the star schema and verify the counts.
--   3. Check Section 9: 192 / 192 / 7,326 / 7,326 / 7,326,
--      distinct IDTEACH 192, null IDTEACH 0, AVG 9.67 / 382.87.
-- ----------------------------------------------------------------------------
-- Data facts this script is built around, verified in the CSVs:
--   1. Coded missing values are stored as '999999.0' (ASDAGE as '99.0'),
--      NOT '999999' / '99'. Every float below therefore uses
--      CASE ... IN ('', '999999', '999999.0') to produce NULL.
--   2. Fact_StudentWellbeing_Raw has NO school (ACBG*) columns -- the SSIS
--      school step was a Lookup only. School columns come from a staging
--      load of the school CSV (Stg_School), joined via Dim_School.
--   3. IDs arrive float-formatted ('5001.0', '50010301.0'). They are
--      normalised with CAST(CAST(CAST(... AS FLOAT) AS INT) AS VARCHAR(50)).
--   4. Clean fact is 39 columns, including IDTEACH, with four FKs:
--      FK_Fact_School, FK_Fact_Teacher, FK_Fact_Home, FK_Fact_Demo.
-- ============================================================================

-- ============================================================================
-- 0. DESTRUCTION OF THE WHOLE DATABASE -- clean rerun from scratch.
--    The SSIS output tables are first preserved in tempdb, the database
--    is dropped and recreated empty, then the preserved tables are
--    restored. Everything else (fact, dimensions, staging) is rebuilt
--    by Sections 1-8. This replaces the old SQLQuery2.sql scratch file:
--    all table-removal queries needed for a rerun live here.
-- ============================================================================
USE master;
GO

-- 0a. Preserve SSIS output (Raw + audit tables) in tempdb, if present.
DROP TABLE IF EXISTS tempdb.dbo.BI_Raw_Backup;
DROP TABLE IF EXISTS tempdb.dbo.BI_AuditRejected_Backup;
DROP TABLE IF EXISTS tempdb.dbo.BI_AuditNoMatch_Backup;
DROP TABLE IF EXISTS tempdb.dbo.BI_AuditLog_Backup;
GO
IF DB_ID(N'bi-project-v2') IS NOT NULL
BEGIN
    IF OBJECT_ID(N'[bi-project-v2].dbo.Fact_StudentWellbeing_Raw', N'U') IS NOT NULL
        SELECT * INTO tempdb.dbo.BI_Raw_Backup
        FROM [bi-project-v2].dbo.Fact_StudentWellbeing_Raw;
    IF OBJECT_ID(N'[bi-project-v2].dbo.Audit_RejectedRows', N'U') IS NOT NULL
        SELECT * INTO tempdb.dbo.BI_AuditRejected_Backup
        FROM [bi-project-v2].dbo.Audit_RejectedRows;
    IF OBJECT_ID(N'[bi-project-v2].dbo.Audit_NoMatchSchool', N'U') IS NOT NULL
        SELECT * INTO tempdb.dbo.BI_AuditNoMatch_Backup
        FROM [bi-project-v2].dbo.Audit_NoMatchSchool;
    IF OBJECT_ID(N'[bi-project-v2].dbo.Audit_LoadLog', N'U') IS NOT NULL
        SELECT * INTO tempdb.dbo.BI_AuditLog_Backup
        FROM [bi-project-v2].dbo.Audit_LoadLog;
END
GO

-- 0b. Drop the whole database and recreate it empty.
IF DB_ID(N'bi-project-v2') IS NOT NULL
BEGIN
    ALTER DATABASE [bi-project-v2] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [bi-project-v2];
END
GO
CREATE DATABASE [bi-project-v2];
GO
USE [bi-project-v2];
GO

-- 0c. Restore the preserved SSIS output into the fresh database.
IF OBJECT_ID(N'tempdb.dbo.BI_Raw_Backup', N'U') IS NOT NULL
BEGIN
    SELECT * INTO dbo.Fact_StudentWellbeing_Raw FROM tempdb.dbo.BI_Raw_Backup;
    DROP TABLE tempdb.dbo.BI_Raw_Backup;
END
IF OBJECT_ID(N'tempdb.dbo.BI_AuditRejected_Backup', N'U') IS NOT NULL
BEGIN
    SELECT * INTO dbo.Audit_RejectedRows FROM tempdb.dbo.BI_AuditRejected_Backup;
    DROP TABLE tempdb.dbo.BI_AuditRejected_Backup;
END
IF OBJECT_ID(N'tempdb.dbo.BI_AuditNoMatch_Backup', N'U') IS NOT NULL
BEGIN
    SELECT * INTO dbo.Audit_NoMatchSchool FROM tempdb.dbo.BI_AuditNoMatch_Backup;
    DROP TABLE tempdb.dbo.BI_AuditNoMatch_Backup;
END
IF OBJECT_ID(N'tempdb.dbo.BI_AuditLog_Backup', N'U') IS NOT NULL
BEGIN
    SELECT * INTO dbo.Audit_LoadLog FROM tempdb.dbo.BI_AuditLog_Backup;
    DROP TABLE tempdb.dbo.BI_AuditLog_Backup;
END
GO

-- 0d. Audit tables: create empty if this is the first run (SSIS fills them).
IF OBJECT_ID(N'dbo.Audit_RejectedRows', N'U') IS NULL
    CREATE TABLE dbo.Audit_RejectedRows (
        IDSTUD VARCHAR(50), IDSCHOOL NVARCHAR(50), ASBGSB VARCHAR(50),
        BullyingTier NVARCHAR(50), RejectReason NVARCHAR(100),
        RejectDate DATETIME DEFAULT GETDATE()
    );
IF OBJECT_ID(N'dbo.Audit_NoMatchSchool', N'U') IS NULL
    CREATE TABLE dbo.Audit_NoMatchSchool (
        IDSTUD VARCHAR(50), IDSCHOOL NVARCHAR(50), ASBGSB VARCHAR(50),
        BullyingTier NVARCHAR(50), RejectReason NVARCHAR(100),
        RejectDate DATETIME DEFAULT GETDATE()
    );
IF OBJECT_ID(N'dbo.Audit_LoadLog', N'U') IS NULL
    CREATE TABLE dbo.Audit_LoadLog (
        LoadID INT IDENTITY(1,1) PRIMARY KEY,
        LoadedRows INT, RejectedRows INT,
        LoadDate DATETIME DEFAULT GETDATE()
    );
GO

-- 0e. Guard: without the SSIS load there is nothing to build from.
IF OBJECT_ID(N'dbo.Fact_StudentWellbeing_Raw', N'U') IS NULL
    THROW 50001, 'Fact_StudentWellbeing_Raw is missing. Run the SSIS package first, then rerun this script.', 1;
GO

-- 0f. Remove every warehouse table this script rebuilds (fact first,
--     it holds the FKs), so Sections 1-8 always start clean.
--     On a fresh database from 0b these are no-ops; they also make any
--     partial rerun safe. Optional full-reload reset, if ever needed
--     before rerunning SSIS (from the deleted SQLQuery2.sql):
--       TRUNCATE TABLE dbo.Fact_StudentWellbeing_Raw;
--       TRUNCATE TABLE dbo.Dim_School;
--       TRUNCATE TABLE dbo.Audit_RejectedRows;
--       TRUNCATE TABLE dbo.Audit_NoMatchSchool;
--     Audit_LoadLog is never truncated: it appends one row per run.
DROP TABLE IF EXISTS dbo.Fact_StudentWellbeing;
DROP TABLE IF EXISTS dbo.Dim_School;
DROP TABLE IF EXISTS dbo.Dim_Teacher;
DROP TABLE IF EXISTS dbo.Dim_HomeContext;
DROP TABLE IF EXISTS dbo.Dim_StudentDemographics;
DROP TABLE IF EXISTS dbo.Stg_School;
GO

-- 1. Staging school table -- 101 columns, exactly the school CSV header order.
--    All VARCHAR(50); values are normalised after the load.
CREATE TABLE dbo.Stg_School (
    IDCNTRY VARCHAR(50), IDPOP VARCHAR(50), IDGRADER VARCHAR(50), IDGRADE VARCHAR(50),
    IDSCHOOL VARCHAR(50), ITLANG_CQ VARCHAR(50), LCID_CQ VARCHAR(50),
    ACBG03A VARCHAR(50), ACBG03B VARCHAR(50), ACBG04 VARCHAR(50),
    ACBG05A VARCHAR(50), ACBG05B VARCHAR(50),
    ACBG06A VARCHAR(50), ACBG06B VARCHAR(50), ACBG06C VARCHAR(50),
    ACBG07A VARCHAR(50), ACBG07B VARCHAR(50), ACBG07C VARCHAR(50),
    ACBG08 VARCHAR(50), ACBG09 VARCHAR(50),
    ACBG10AA VARCHAR(50), ACBG10AB VARCHAR(50), ACBG10AC VARCHAR(50), ACBG10AD VARCHAR(50),
    ACBG10AE VARCHAR(50), ACBG10AF VARCHAR(50), ACBG10AG VARCHAR(50), ACBG10AH VARCHAR(50),
    ACBG10AI VARCHAR(50), ACBG10AJ VARCHAR(50),
    ACBG10BA VARCHAR(50), ACBG10BB VARCHAR(50), ACBG10BC VARCHAR(50), ACBG10BD VARCHAR(50),
    ACBG11A VARCHAR(50), ACBG11B VARCHAR(50), ACBG11C VARCHAR(50), ACBG11D VARCHAR(50),
    ACBG11E VARCHAR(50), ACBG11F VARCHAR(50), ACBG11G VARCHAR(50), ACBG11H VARCHAR(50),
    ACBG11I VARCHAR(50), ACBG11J VARCHAR(50), ACBG11K VARCHAR(50), ACBG11L VARCHAR(50),
    ACBG12A VARCHAR(50), ACBG12B VARCHAR(50), ACBG12C VARCHAR(50), ACBG12D VARCHAR(50),
    ACBG12E VARCHAR(50), ACBG12F VARCHAR(50), ACBG12G VARCHAR(50), ACBG12H VARCHAR(50),
    ACBG12I VARCHAR(50), ACBG12J VARCHAR(50),
    ACBG13 VARCHAR(50),
    ACBG14A VARCHAR(50), ACBG14B VARCHAR(50), ACBG14C VARCHAR(50), ACBG14D VARCHAR(50),
    ACBG14E VARCHAR(50), ACBG14F VARCHAR(50), ACBG14G VARCHAR(50), ACBG14H VARCHAR(50),
    ACBG14I VARCHAR(50), ACBG14J VARCHAR(50), ACBG14K VARCHAR(50), ACBG14L VARCHAR(50),
    ACBG14M VARCHAR(50), ACBG14N VARCHAR(50),
    ACBG15 VARCHAR(50), ACBG16 VARCHAR(50), ACBG17 VARCHAR(50),
    ACBG18A VARCHAR(50), ACBG18B VARCHAR(50), ACBG18C VARCHAR(50),
    ACBG19 VARCHAR(50), ACBG20 VARCHAR(50),
    ACBG21A VARCHAR(50), ACBG21B VARCHAR(50), ACBG21C VARCHAR(50),
    ACBG21D VARCHAR(50), ACBG21E VARCHAR(50), ACBG21F VARCHAR(50),
    SCHWGT VARCHAR(50), STOTWGTU VARCHAR(50), WGTADJ1 VARCHAR(50), WGTFAC1 VARCHAR(50),
    JKCREP VARCHAR(50), JKCZONE VARCHAR(50),
    ACBGRRS VARCHAR(50), ACDGRRS VARCHAR(50), ACBGEAS VARCHAR(50), ACDGEAS VARCHAR(50),
    ACBGDAS VARCHAR(50), ACDGDAS VARCHAR(50), ACDGSBC VARCHAR(50), ACDGTIHY VARCHAR(50),
    VERSION VARCHAR(50), SCOPE VARCHAR(50)
);
GO

BULK INSERT dbo.Stg_School
FROM 'C:\Users\mohan\Documents\bi-project\data-v2\pirls2021_egypt_school.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK);
GO

-- 2. Dim_School: one row per school, 192 rows, wide (from Stg_School, not Raw).
CREATE TABLE dbo.Dim_School (
    IDSCHOOL VARCHAR(50) NOT NULL PRIMARY KEY,
    ACBG03A VARCHAR(50), ACBG03B VARCHAR(50), ACBG04 VARCHAR(50),
    ACBG05A VARCHAR(50), ACBG05B VARCHAR(50),
    ACBG06A VARCHAR(50), ACBG06B VARCHAR(50), ACBG06C VARCHAR(50),
    ACBG07A VARCHAR(50), ACBG07B VARCHAR(50), ACBG07C VARCHAR(50),
    ACBG08 VARCHAR(50), ACBG09 VARCHAR(50),
    ACBG13 VARCHAR(50), ACBG14B VARCHAR(50), ACBG15 VARCHAR(50), ACBG16 VARCHAR(50), ACBG17 VARCHAR(50),
    ACBG18A VARCHAR(50), ACBG18B VARCHAR(50), ACBG18C VARCHAR(50),
    ACBG19 VARCHAR(50), ACBG20 VARCHAR(50),
    ACBGRRS VARCHAR(50), ACBGEAS VARCHAR(50), ACBGDAS VARCHAR(50)
);
GO

INSERT INTO dbo.Dim_School
    (IDSCHOOL, ACBG03A, ACBG03B, ACBG04, ACBG05A, ACBG05B, ACBG06A, ACBG06B, ACBG06C,
     ACBG07A, ACBG07B, ACBG07C, ACBG08, ACBG09, ACBG13, ACBG14B, ACBG15, ACBG16, ACBG17,
     ACBG18A, ACBG18B, ACBG18C, ACBG19, ACBG20, ACBGRRS, ACBGEAS, ACBGDAS)
SELECT DISTINCT
    CAST(CAST(CAST(IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50)),
    ACBG03A, ACBG03B, ACBG04, ACBG05A, ACBG05B, ACBG06A, ACBG06B, ACBG06C,
    ACBG07A, ACBG07B, ACBG07C, ACBG08, ACBG09, ACBG13, ACBG14B, ACBG15, ACBG16, ACBG17,
    ACBG18A, ACBG18B, ACBG18C, ACBG19, ACBG20, ACBGRRS, ACBGEAS, ACBGDAS
FROM dbo.Stg_School;
GO

-- 3. Dim_Teacher: one row per teacher, 192 rows, from Raw.
CREATE TABLE dbo.Dim_Teacher (
    IDTEACH VARCHAR(50) NOT NULL PRIMARY KEY,
    IDCLASS VARCHAR(50),
    IDSCHOOL VARCHAR(50),
    NTEACH VARCHAR(50)
);
GO

INSERT INTO dbo.Dim_Teacher (IDTEACH, IDCLASS, IDSCHOOL, NTEACH)
SELECT DISTINCT
    CAST(CAST(CAST(IDTEACH AS FLOAT) AS INT) AS VARCHAR(50)),
    IDCLASS,
    CAST(CAST(CAST(IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50)),
    NTEACH
FROM dbo.Fact_StudentWellbeing_Raw;
GO

-- 4. Dim_HomeContext: one row per student, 7,326 rows, from Raw.
CREATE TABLE dbo.Dim_HomeContext (
    IDSTUD VARCHAR(50) NOT NULL PRIMARY KEY,
    ASBH01A VARCHAR(50), ASBH02A VARCHAR(50), ASBH03A VARCHAR(50), ASBH04 VARCHAR(50),
    ASBH05B VARCHAR(50), ASBH06 VARCHAR(50), ASBH09 VARCHAR(50), ASBH10 VARCHAR(50),
    ASBH12 VARCHAR(50), ASBH13 VARCHAR(50),
    ASBHSES VARCHAR(50), ASBHELA VARCHAR(50)
);
GO

INSERT INTO dbo.Dim_HomeContext
    (IDSTUD, ASBH01A, ASBH02A, ASBH03A, ASBH04, ASBH05B, ASBH06, ASBH09, ASBH10,
     ASBH12, ASBH13, ASBHSES, ASBHELA)
SELECT DISTINCT
    IDSTUD, ASBH01A, ASBH02A, ASBH03A, ASBH04, ASBH05B, ASBH06, ASBH09, ASBH10,
    ASBH12, ASBH13, ASBHSES, ASBHELA
FROM dbo.Fact_StudentWellbeing_Raw;
GO

-- 5. Dim_StudentDemographics: one row per student, 7,326 rows, from Raw.
CREATE TABLE dbo.Dim_StudentDemographics (
    IDSTUD VARCHAR(50) NOT NULL PRIMARY KEY,
    ASBG01 VARCHAR(50),
    ASDAGE FLOAT,
    ASBG03 VARCHAR(50),
    ASBG04 VARCHAR(50)
);
GO

INSERT INTO dbo.Dim_StudentDemographics (IDSTUD, ASBG01, ASDAGE, ASBG03, ASBG04)
SELECT DISTINCT
    IDSTUD, ASBG01,
    CASE WHEN [Student Data Conversion.ASDAGE] = 99 THEN NULL ELSE [Student Data Conversion.ASDAGE] END,
    ASBG03, ASBG04
FROM dbo.Fact_StudentWellbeing_Raw;
GO

-- 6. Clean fact: Fact_StudentWellbeing, 7,326 rows x 39 columns.
--    IDTEACH added 28 Nov 2026 (audit fix): every fact student has one teacher,
--    verified in the CSVs -- 7,326 fact students, 192 distinct IDTEACH, 0 nulls.
--    School columns (ACBGRRS, ACBGEAS, ACBGDAS, ACBG15, ACBG08, ACBG14B)
--    come from Dim_School via the IDSCHOOL join, because Raw has none.
CREATE TABLE dbo.Fact_StudentWellbeing (
    IDSTUD VARCHAR(50) NOT NULL PRIMARY KEY,
    IDSCHOOL VARCHAR(50) NOT NULL,
    IDTEACH VARCHAR(50),
    BullyingScore FLOAT,
    BullyingTier VARCHAR(50),
    ReadingScore FLOAT,
    Gender VARCHAR(50),
    Age FLOAT,
    SenseOfBelonging FLOAT,
    DisciplineAndSafety FLOAT,
    EarlyReadingActivities FLOAT,
    LikesReading FLOAT,
    HomeResourcesForLearning FLOAT,
    ConfidentInReading FLOAT,
    HomeSES FLOAT,
    HomeEarlyLiteracy FLOAT,
    SchoolReadingResources FLOAT,
    SchoolEmphasisAcademicSuccess FLOAT,
    SchoolDisciplineAndSafety FLOAT,
    ASBR02A VARCHAR(50), ASBR07C VARCHAR(50), ASBR08F VARCHAR(50), ASBR04 VARCHAR(50),
    ASBG09E VARCHAR(50), ASBG09D VARCHAR(50), ASBG07A VARCHAR(50),
    ACBG15 VARCHAR(50), ACBG08 VARCHAR(50), ACBG14B VARCHAR(50),
    SchoolMean_SenseOfBelonging FLOAT,
    Dev_SenseOfBelonging FLOAT,
    SchoolMean_DisciplineAndSafety FLOAT,
    Dev_DisciplineAndSafety FLOAT,
    SchoolMean_ConfidentInReading FLOAT,
    Dev_ConfidentInReading FLOAT,
    SchoolMean_LikesReading FLOAT,
    Dev_LikesReading FLOAT,
    SchoolMean_EarlyReadingActivities FLOAT,
    Dev_EarlyReadingActivities FLOAT
);
GO

INSERT INTO dbo.Fact_StudentWellbeing
    (IDSTUD, IDSCHOOL, IDTEACH, BullyingScore, BullyingTier, ReadingScore,
     Gender, Age, SenseOfBelonging, DisciplineAndSafety, EarlyReadingActivities,
     LikesReading, HomeResourcesForLearning, ConfidentInReading, HomeSES, HomeEarlyLiteracy,
     SchoolReadingResources, SchoolEmphasisAcademicSuccess, SchoolDisciplineAndSafety,
     ASBR02A, ASBR07C, ASBR08F, ASBR04, ASBG09E, ASBG09D, ASBG07A, ACBG15, ACBG08, ACBG14B,
     SchoolMean_SenseOfBelonging, Dev_SenseOfBelonging,
     SchoolMean_DisciplineAndSafety, Dev_DisciplineAndSafety,
     SchoolMean_ConfidentInReading, Dev_ConfidentInReading,
     SchoolMean_LikesReading, Dev_LikesReading,
     SchoolMean_EarlyReadingActivities, Dev_EarlyReadingActivities)
SELECT
    r.IDSTUD,
    CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50)) AS IDSCHOOL,
    CAST(CAST(CAST(r.IDTEACH AS FLOAT) AS INT) AS VARCHAR(50)) AS IDTEACH,
    CASE WHEN LTRIM(RTRIM(r.ASBGSB)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSB AS FLOAT) END,
    r.BullyingTier,
    (CAST(r.ASRREA01 AS FLOAT) + CAST(r.ASRREA02 AS FLOAT) + CAST(r.ASRREA03 AS FLOAT)
     + CAST(r.ASRREA04 AS FLOAT) + CAST(r.ASRREA05 AS FLOAT)) / 5.0,
    r.ASBG01,
    CASE WHEN r.[Student Data Conversion.ASDAGE] = 99 THEN NULL ELSE r.[Student Data Conversion.ASDAGE] END,
    CASE WHEN LTRIM(RTRIM(r.ASBGSSB)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSSB AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBGDRL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGDRL AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBGERL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGERL AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBGSLR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSLR AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBGHRL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGHRL AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBGSCR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSCR AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBHSES)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBHSES AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(r.ASBHELA)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBHELA AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(s.ACBGRRS)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(s.ACBGRRS AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(s.ACBGEAS)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(s.ACBGEAS AS FLOAT) END,
    CASE WHEN LTRIM(RTRIM(s.ACBGDAS)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(s.ACBGDAS AS FLOAT) END,
    r.ASBR02A, r.ASBR07C, r.ASBR08F, r.ASBR04,
    r.ASBG09E, r.ASBG09D, r.ASBG07A,
    s.ACBG15, s.ACBG08, s.ACBG14B,
    AVG(CASE WHEN LTRIM(RTRIM(r.ASBGSSB)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSSB AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    CASE WHEN LTRIM(RTRIM(r.ASBGSSB)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSSB AS FLOAT) END
      - AVG(CASE WHEN LTRIM(RTRIM(r.ASBGSSB)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSSB AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    AVG(CASE WHEN LTRIM(RTRIM(r.ASBGDRL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGDRL AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    CASE WHEN LTRIM(RTRIM(r.ASBGDRL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGDRL AS FLOAT) END
      - AVG(CASE WHEN LTRIM(RTRIM(r.ASBGDRL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGDRL AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    AVG(CASE WHEN LTRIM(RTRIM(r.ASBGSCR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSCR AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    CASE WHEN LTRIM(RTRIM(r.ASBGSCR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSCR AS FLOAT) END
      - AVG(CASE WHEN LTRIM(RTRIM(r.ASBGSCR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSCR AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    AVG(CASE WHEN LTRIM(RTRIM(r.ASBGSLR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSLR AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    CASE WHEN LTRIM(RTRIM(r.ASBGSLR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSLR AS FLOAT) END
      - AVG(CASE WHEN LTRIM(RTRIM(r.ASBGSLR)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGSLR AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    AVG(CASE WHEN LTRIM(RTRIM(r.ASBGERL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGERL AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50))),
    CASE WHEN LTRIM(RTRIM(r.ASBGERL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGERL AS FLOAT) END
      - AVG(CASE WHEN LTRIM(RTRIM(r.ASBGERL)) IN ('', '999999', '999999.0') THEN NULL ELSE CAST(r.ASBGERL AS FLOAT) END) OVER (PARTITION BY CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50)))
FROM dbo.Fact_StudentWellbeing_Raw r
LEFT JOIN dbo.Dim_School s
  ON CAST(CAST(CAST(r.IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50)) = s.IDSCHOOL;
GO

-- 7. Drop the staging table -- Dims and fact are already built from it.
DROP TABLE IF EXISTS dbo.Stg_School;
GO

-- 8. FKs on the clean fact -- four, once each (no duplicate FK_Fact_School).
--    FK_Fact_Teacher added 28 Nov 2026 (audit fix): Dim_Teacher is no longer orphaned.
ALTER TABLE dbo.Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_School FOREIGN KEY (IDSCHOOL) REFERENCES dbo.Dim_School (IDSCHOOL);
ALTER TABLE dbo.Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_Teacher FOREIGN KEY (IDTEACH) REFERENCES dbo.Dim_Teacher (IDTEACH);
ALTER TABLE dbo.Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_Home FOREIGN KEY (IDSTUD) REFERENCES dbo.Dim_HomeContext (IDSTUD);
ALTER TABLE dbo.Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_Demo FOREIGN KEY (IDSTUD) REFERENCES dbo.Dim_StudentDemographics (IDSTUD);
GO

-- 9. Count checks -- expected values on the right.
SELECT COUNT(*) FROM dbo.Dim_School; -- 192
SELECT COUNT(*) FROM dbo.Dim_Teacher; -- 192
SELECT COUNT(*) FROM dbo.Dim_HomeContext; -- 7326
SELECT COUNT(*) FROM dbo.Dim_StudentDemographics; -- 7326
SELECT COUNT(*) FROM dbo.Fact_StudentWellbeing; -- 7326
SELECT COUNT(DISTINCT IDTEACH) FROM dbo.Fact_StudentWellbeing; -- 192
SELECT COUNT(*) FROM dbo.Fact_StudentWellbeing WHERE IDTEACH IS NULL; -- 0
SELECT AVG(BullyingScore), AVG(ReadingScore) FROM dbo.Fact_StudentWellbeing; -- 9.67 / 382.87
GO
