USE [bi-project-v1];
GO

-- Drop the Dim tables first, so you can re-run this safely
DROP TABLE IF EXISTS Dim_School;
DROP TABLE IF EXISTS Dim_Teacher;
DROP TABLE IF EXISTS Dim_HomeContext;
DROP TABLE IF EXISTS Dim_StudentDemographics;
GO

-- Dim_School: one row per school, 192 rows
SELECT DISTINCT
    [IDSCHOOL],
    [ACBG03A], [ACBG03B], [ACBG04],
    [ACBG05A], [ACBG05B],
    [ACBG06A], [ACBG06B], [ACBG06C],
    [ACBG07A], [ACBG07B], [ACBG07C],
    [ACBG08], [ACBG09],
    [ACBG13], [ACBG15], [ACBG16], [ACBG17],
    [ACBG18A], [ACBG18B], [ACBG18C],
    [ACBG19], [ACBG20],
    [ACBGRRS], [ACBGEAS], [ACBGDAS]
INTO Dim_School
FROM Fact_StudentWellbeing;
GO

-- Dim_Teacher: one row per teacher, 192 rows
SELECT DISTINCT
    [IDTEACH], [IDCLASS], [IDSCHOOL], [NTEACH]
INTO Dim_Teacher
FROM Fact_StudentWellbeing;
GO

-- Dim_HomeContext: one row per student, 7,326 rows
SELECT DISTINCT
    [IDSTUD],
    [ASBH01A], [ASBH02A], [ASBH03A], [ASBH04],
    [ASBH05B], [ASBH06], [ASBH09], [ASBH10],
    [ASBH12], [ASBH13],
    [ASBHSES], [ASBHELA]
INTO Dim_HomeContext
FROM Fact_StudentWellbeing;
GO

-- Dim_StudentDemographics: one row per student, 7,326 rows
SELECT DISTINCT
    [IDSTUD], [ASBG01], [ASDAGE], [ASBG03], [ASBG04]
INTO Dim_StudentDemographics
FROM Fact_StudentWellbeing;
GO

-- FIX: SELECT INTO makes every column nullable,
-- and a primary key can't sit on a nullable column,
-- so make the key columns NOT NULL first
ALTER TABLE Dim_School ALTER COLUMN [IDSCHOOL] varchar(50) NOT NULL;
ALTER TABLE Dim_Teacher ALTER COLUMN [IDTEACH] varchar(50) NOT NULL;
ALTER TABLE Dim_HomeContext ALTER COLUMN [IDSTUD] varchar(50) NOT NULL;
ALTER TABLE Dim_StudentDemographics ALTER COLUMN [IDSTUD] varchar(50) NOT NULL;
GO

-- Primary keys
ALTER TABLE Dim_School ADD CONSTRAINT PK_Dim_School PRIMARY KEY ([IDSCHOOL]);
ALTER TABLE Dim_Teacher ADD CONSTRAINT PK_Dim_Teacher PRIMARY KEY ([IDTEACH]);
ALTER TABLE Dim_HomeContext ADD CONSTRAINT PK_Dim_HomeContext PRIMARY KEY ([IDSTUD]);
ALTER TABLE Dim_StudentDemographics ADD CONSTRAINT PK_Dim_StudentDemographics PRIMARY KEY ([IDSTUD]);
GO

-- Relationships: Fact -> each Dim
ALTER TABLE Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_School FOREIGN KEY ([IDSCHOOL]) REFERENCES Dim_School ([IDSCHOOL]);
ALTER TABLE Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_Teacher FOREIGN KEY ([IDTEACH]) REFERENCES Dim_Teacher ([IDTEACH]);
ALTER TABLE Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_Home FOREIGN KEY ([IDSTUD]) REFERENCES Dim_HomeContext ([IDSTUD]);
ALTER TABLE Fact_StudentWellbeing ADD CONSTRAINT FK_Fact_Student FOREIGN KEY ([IDSTUD]) REFERENCES Dim_StudentDemographics ([IDSTUD]);
GO


-- SELECT COUNT(*) FROM Dim_School;              -- expect 192
-- SELECT COUNT(*) FROM Dim_Teacher;             -- expect 192
-- SELECT COUNT(*) FROM Dim_HomeContext;         -- expect 7326
-- SELECT COUNT(*) FROM Dim_StudentDemographics; -- expect 7326
-- SELECT COUNT(*) FROM Fact_StudentWellbeing;   -- expect 7326, unchanged