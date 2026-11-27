DROP TABLE IF EXISTS dbo.Fact_StudentWellbeing_Clean;

CREATE TABLE dbo.Fact_StudentWellbeing_Clean (
    IDSTUD VARCHAR(50) NOT NULL PRIMARY KEY,
    IDSCHOOL VARCHAR(50) NOT NULL,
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

INSERT INTO dbo.Fact_StudentWellbeing_Clean
    (IDSTUD, IDSCHOOL, BullyingScore, BullyingTier, ReadingScore,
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
    IDSTUD,
    CAST(CAST(CAST(IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50)) AS IDSCHOOL,
    CAST(ASBGSB AS FLOAT),
    BullyingTier,
    (CAST(ASRREA01 AS FLOAT) + CAST(ASRREA02 AS FLOAT) + CAST(ASRREA03 AS FLOAT)
     + CAST(ASRREA04 AS FLOAT) + CAST(ASRREA05 AS FLOAT)) / 5.0,
    ASBG01,
    CAST(ASDAGE AS FLOAT),
    CAST(ASBGSSB AS FLOAT),
    CAST(ASBGDRL AS FLOAT),
    CAST(ASBGERL AS FLOAT),
    CAST(ASBGSLR AS FLOAT),
    CAST(ASBGHRL AS FLOAT),
    CAST(ASBGSCR AS FLOAT),
    CAST(ASBHSES AS FLOAT),
    CAST(ASBHELA AS FLOAT),
    CAST(ACBGRRS AS FLOAT),
    CAST(ACBGEAS AS FLOAT),
    CAST(ACBGDAS AS FLOAT),
    ASBR02A, ASBR07C, ASBR08F, ASBR04,
    ASBG09E, ASBG09D, ASBG07A,
    ACBG15, ACBG08, ACBG14B,
    AVG(CAST(ASBGSSB AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    CAST(ASBGSSB AS FLOAT) - AVG(CAST(ASBGSSB AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    AVG(CAST(ASBGDRL AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    CAST(ASBGDRL AS FLOAT) - AVG(CAST(ASBGDRL AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    AVG(CAST(ASBGSCR AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    CAST(ASBGSCR AS FLOAT) - AVG(CAST(ASBGSCR AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    AVG(CAST(ASBGSLR AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    CAST(ASBGSLR AS FLOAT) - AVG(CAST(ASBGSLR AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    AVG(CAST(ASBGERL AS FLOAT)) OVER (PARTITION BY IDSCHOOL),
    CAST(ASBGERL AS FLOAT) - AVG(CAST(ASBGERL AS FLOAT)) OVER (PARTITION BY IDSCHOOL)
FROM dbo.Fact_StudentWellbeing;

ALTER TABLE dbo.Fact_StudentWellbeing_Clean ADD CONSTRAINT FK_Fact_Clean_Home FOREIGN KEY (IDSTUD) REFERENCES dbo.Dim_HomeContext (IDSTUD);
ALTER TABLE dbo.Fact_StudentWellbeing_Clean ADD CONSTRAINT FK_Fact_Clean_Demo FOREIGN KEY (IDSTUD) REFERENCES dbo.Dim_StudentDemographics (IDSTUD);

SELECT COUNT(*) FROM dbo.Fact_StudentWellbeing_Clean;
SELECT DISTINCT TOP 5 IDSCHOOL FROM dbo.Fact_StudentWellbeing_Clean;



ALTER TABLE dbo.Fact_StudentWellbeing_Clean ADD CONSTRAINT FK_Fact_Clean_School FOREIGN KEY (IDSCHOOL) REFERENCES dbo.Dim_School (IDSCHOOL);


-- 1. Drop the old fact table's FK to Dim_School (name varies, so find and drop it by lookup)
DECLARE @fk NVARCHAR(200);
SELECT @fk = fk.name
FROM sys.foreign_keys fk
JOIN sys.foreign_key_columns fkc ON fk.object_id = fkc.constraint_object_id
JOIN sys.tables t ON fkc.parent_object_id = t.object_id
JOIN sys.tables rt ON fkc.referenced_object_id = rt.object_id
WHERE t.name = 'Fact_StudentWellbeing' AND rt.name = 'Dim_School';

IF @fk IS NOT NULL
    EXEC('ALTER TABLE dbo.Fact_StudentWellbeing DROP CONSTRAINT ' + @fk);

-- 2. Clean Dim_School IDSCHOOL to '5001' format (same CAST chain as the clean table)
UPDATE dbo.Dim_School
SET IDSCHOOL = CAST(CAST(CAST(IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50));

-- 3. Clean the old fact table the same way, so it still matches Dim_School
UPDATE dbo.Fact_StudentWellbeing
SET IDSCHOOL = CAST(CAST(CAST(IDSCHOOL AS FLOAT) AS INT) AS VARCHAR(50));

-- 4. Check both sides now match
SELECT DISTINCT TOP 5 IDSCHOOL FROM dbo.Dim_School;
SELECT DISTINCT TOP 5 IDSCHOOL FROM dbo.Fact_StudentWellbeing_Clean;

-- 5. Add the School FK on the clean table
ALTER TABLE dbo.Fact_StudentWellbeing_Clean
ADD CONSTRAINT FK_Fact_Clean_School
FOREIGN KEY (IDSCHOOL) REFERENCES dbo.Dim_School (IDSCHOOL);

-- 6. Re-add the old fact table's FK to Dim_School
ALTER TABLE dbo.Fact_StudentWellbeing
ADD CONSTRAINT FK_Fact_School
FOREIGN KEY (IDSCHOOL) REFERENCES dbo.Dim_School (IDSCHOOL);



SELECT DISTINCT IDSCHOOL FROM dbo.Fact_StudentWellbeing_Clean
WHERE IDSCHOOL NOT IN (SELECT IDSCHOOL FROM dbo.Dim_School);