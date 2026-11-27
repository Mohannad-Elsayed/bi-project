USE [bi-project-v2];

CREATE TABLE dbo.Dim_School (
    IDSCHOOL NVARCHAR(50) NOT NULL PRIMARY KEY
);

CREATE TABLE dbo.Audit_NoMatchSchool (
    IDSTUD NVARCHAR(50),
    IDSCHOOL NVARCHAR(50),
    ASBGSB NVARCHAR(50),
    BullyingTier NVARCHAR(50),
    RejectReason NVARCHAR(100),
    RejectDate DATETIME DEFAULT GETDATE()
);

DROP TABLE dbo.Dim_School;

CREATE TABLE dbo.Dim_School (
    IDSCHOOL NVARCHAR(50) PRIMARY KEY
);




SELECT DATA_TYPE FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'Dim_School' AND COLUMN_NAME = 'IDSCHOOL';

SELECT COUNT(*) FROM dbo.Dim_School;


ALTER TABLE dbo.Audit_NoMatchSchool ALTER COLUMN IDSTUD VARCHAR(50);
ALTER TABLE dbo.Audit_NoMatchSchool ALTER COLUMN ASBGSB VARCHAR(50);






TRUNCATE TABLE dbo.Fact_StudentWellbeing_Raw;
TRUNCATE TABLE dbo.Dim_School;
TRUNCATE TABLE dbo.Audit_RejectedRows;
TRUNCATE TABLE dbo.Audit_NoMatchSchool;



SELECT COUNT(*) FROM dbo.Audit_NoMatchSchool;





SELECT COUNT(*) FROM dbo.Dim_School;          -- 192
SELECT COUNT(*) FROM dbo.Audit_RejectedRows;  -- 653
SELECT COUNT(*) FROM dbo.Audit_NoMatchSchool; -- 0

SELECT * FROM dbo.Audit_LoadLog;



SELECT COUNT(*) FROM dbo.Fact_StudentWellbeing_Raw;  -- 7,326
SELECT COUNT(*) FROM dbo.Dim_School;                  -- 192
SELECT COUNT(*) FROM dbo.Audit_RejectedRows;          -- 653
SELECT COUNT(*) FROM dbo.Audit_NoMatchSchool;         -- 0
SELECT TOP 1 * FROM dbo.Audit_LoadLog ORDER BY LoadID DESC; -- 7326 / 653







SELECT COUNT(*) FROM dbo.Fact_StudentWellbeing WHERE Age IS NOT NULL; -- 7,325



SELECT * FROM dbo.Fact_StudentWellbeing;


