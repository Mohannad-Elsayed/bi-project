-- ============================================================================
-- Reset_Before_SSIS.sql -- run this BEFORE running the SSIS package,
-- whenever Build.sql has run since the last SSIS run.
-- ----------------------------------------------------------------------------
-- Why: the SSIS "Load Dim_School" data flow converts IDSCHOOL to unicode
-- [DT_WSTR] 50 and its OLE DB destination expects Dim_School.IDSCHOOL to
-- be NVARCHAR(50). Build.sql rebuilds Dim_School wide with IDSCHOOL as
-- VARCHAR(50) for the star schema. Running SSIS straight after Build.sql
-- therefore fails validation:
--   Column "IDSCHOOL" cannot convert between unicode and non-unicode
--   string data types.
-- This script resets Dim_School to the single-column NVARCHAR shape the
-- SSIS stage expects. Build.sql later drops the whole database and
-- rebuilds the wide VARCHAR Dim_School, so nothing here is permanent.
--
-- RERUN ORDER, every time:
--   1. Reset_Before_SSIS.sql   (this file, in SSMS)
--   2. SSIS package            (Load Dim_School 192, Raw 7,326, rejected 653)
--   3. Build.sql               (star schema, Section 9 counts)
-- ============================================================================

USE [bi-project-v2];
GO

-- The fact table references Dim_School after a Build.sql run.
-- Drop that foreign key first, otherwise DROP TABLE Dim_School fails.
IF EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Fact_School')
    ALTER TABLE dbo.Fact_StudentWellbeing DROP CONSTRAINT FK_Fact_School;
GO

DROP TABLE IF EXISTS dbo.Dim_School;
GO

-- Single-column shape for the SSIS stage: the Lookup in the main data
-- flow validates every student's IDSCHOOL against these 192 IDs.
CREATE TABLE dbo.Dim_School
(
    IDSCHOOL NVARCHAR(50) NOT NULL PRIMARY KEY
);
GO

-- The package has no Clear Load Tables task, so a rerun APPENDS to Raw
-- and the audit tables (Raw doubled to 14,652 on 6 Dec 2026 and the
-- fact insert failed on duplicate PK). Clear them here instead.
-- Audit_LoadLog is never truncated: it appends one row per run.
IF OBJECT_ID(N'dbo.Fact_StudentWellbeing_Raw', N'U') IS NOT NULL
    TRUNCATE TABLE dbo.Fact_StudentWellbeing_Raw;
IF OBJECT_ID(N'dbo.Audit_RejectedRows', N'U') IS NOT NULL
    TRUNCATE TABLE dbo.Audit_RejectedRows;
IF OBJECT_ID(N'dbo.Audit_NoMatchSchool', N'U') IS NOT NULL
    TRUNCATE TABLE dbo.Audit_NoMatchSchool;
GO

PRINT 'Dim_School reset, Raw and audit tables cleared. Run SSIS now, then Build.sql.';
GO