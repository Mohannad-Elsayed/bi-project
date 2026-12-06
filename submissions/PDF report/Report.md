# Business Intelligence — Final Project Report

## Primary-School Bullying Exposure and Safe-School Intervention Targeting

**PIRLS 2021 Egypt, Grade 4**
SSIS ETL · SQL Server star schema · Power BI dashboard · Decision Tree machine learning

| Item | Detail |
|---|---|
| Team / Group No. | 22 |
| Assigned domain | Education |
| Database | `bi-project-v2` on `localhost\MSSQLSERVER01` |
| Repository | github.com/Mohannad-Elsayed/bi-project |

### Team members

| # | Member | ID |
|---|---|---|
| 1 | Helmy Nasser Helmy | 212130287 |
| 2 | Alaa Mohamed Abdullah | 212130558 |
| 3 | Mohannad Mohamed Ahmed | 212301128 |
| 4 | Ahmed Abdelwahed Abdelhakim | 212400064 |
| 5 | Ahmed Ali Abdelrahim | 212400067 |
| 6 | Moamen Mohamed Ali | 212400701 |

### Deliverables

1. SSIS package (`.dtsx`) + project files (`.slnx`, `.dtproj`,
   `Project.params`, `OLEDB_bi_project_v2.conmgr`)
2. SQL scripts (`Reset_Before_SSIS.sql`, `Build.sql`)
3. Power BI dashboard (`.pbix`)
4. Machine learning notebook (`ml-v3.ipynb` + `fact-v2.csv` input)
5. Original datasets — 4 SPSS (`.sav`) files, derived `csv/` folder,
   `sav-to-csv.py` converter, `link.txt` source link
6. This report (PDF)

---

## 1. Overview and business problem

A school system cannot send counsellors to every school at once.
Support must go first to the schools that need it most.

This project ranks Egypt's PIRLS 2021 primary schools by bullying exposure.
It also finds which school conditions predict high exposure.

The workflow has four connected layers:

1. **SSIS** extracts and cleans the survey data.
2. **SQL Server** stores it as a star schema.
3. **Power BI** shows exposure, drivers, and a ranked school list.
4. **Machine learning** predicts each school's mean bullying score.

Predictions are out-of-fold.
No school is scored by a model that trained on it.

### Business questions

1. How large is bullying exposure overall?
2. Does exposure track reading achievement?
3. Which school conditions track exposure?
4. Which schools rank highest risk under the model?
5. Does adding reading scores improve prediction?

### Reading the target

- `BullyingScore` is the PIRLS Student Bullying scale, `ASBGSB`.
- Higher score = **less** bullying.
- Range: 3.16–12.57. Mean: **9.67**.

| Tier | Score |
|---|---|
| Often | ≤ 6 |
| Sometimes | > 6 to 9 |
| Rarely | > 9 to 11 |
| Almost never | > 11 |

---

## 2. Dataset

### Source

- PIRLS 2021 International Database, IEA.
- Egypt, Grade 4. Source: pirls2021.org/data
- PIRLS runs every five years. 2021 is the newest released Egypt cycle.
- Downloaded as SPSS files. Exported to staging CSVs for SSIS.
- Schools are anonymised. Only `IDSCHOOL` is available, no school names.

### Original files — before

| Original file | Grain | Rows | Columns |
|---|---|---:|---:|
| `ASGEGYR5.sav` — student | Student | 7,979 | 155 |
| `ASHEGYR5.sav` — home | Student | 7,979 | 118 |
| `ASTEGYR5.sav` — teacher | Student (192 teachers) | 7,979 | 49 |
| `ACGEGYR5.sav` — school | School | 192 | 101 |

Total raw columns across files: **423**.
Most are questionnaire items not needed for this problem.
Only selected columns enter the warehouse.

### Key raw columns

| Column | File | Meaning |
|---|---|---|
| `IDSTUD` | Student / home / teacher | Student ID |
| `IDSCHOOL` | All | School ID |
| `IDTEACH` | Teacher | Teacher ID |
| `ASBGSB` | Student | Bullying scale — target |
| `ASRREA01`–`ASRREA05` | Student | Reading plausible values |
| `ASBG01` | Student | Gender, coded 1 / 2 |
| `ASDAGE` | Student | Age |
| `ASBGSSB` | Student | Sense of belonging |
| `ASBGDRL` | Student | Discipline and safety |
| `ASBGERL` | Student | Early reading activities |
| `ASBGSLR` | Student | Likes reading |
| `ASBGHRL` | Student | Home resources for learning |
| `ASBGSCR` | Student | Confident in reading |
| `ASBHSES` | Home | Home socioeconomic status |
| `ASBHELA` | Home | Home early literacy activities |
| `ACBGRRS` | School | School reading resources |
| `ACBGEAS` | School | Emphasis on academic success |
| `ACBGDAS` | School | Principal-reported discipline and safety |

### Data quality issues found

1. **Coded missing values.** Missing is stored as `999999.0`, not blank.
   `ASDAGE` uses `99.0`. A plain `NULLIF(col,'999999')` misses them.
2. **Missing target.** `ASBGSB` is `999999` in 535 rows, blank in 118 rows.
   Total No Score: **653 rows, 8.2%**.
3. **Float-formatted IDs.** IDs arrive as `5001.0`, `50010301.0`.
   They are normalised to `5001`, `50010301`.
4. **Student-grain teacher file.** 7,979 rows, 192 distinct teachers.
   The join to students is on `IDSTUD`, not `IDTEACH`.
5. **Reading is one dimension.** `ASRREA01`–`05` are five plausible values
   for the same reading ability, not five skills.
   Using all five would count reading five times.
   Standard practice: their mean, one `ReadingScore` column.

### Coded missing counts, raw files

| Column | Description | `999999` count |
|---|---|---:|
| `ASBGSB` | Bullying scale, target. Higher = less bullying | 535 (+118 blank) |
| `ASBGSSB` | Sense of school belonging, student-reported | 627 |
| `ASBGDRL` | School discipline and safety, student-reported | 767 |
| `ASBGSCR` | Confident in reading, student-reported | 883 |
| `ASBGSLR` | Likes reading, student-reported | 581 |
| `ASBGERL` | Early reading activities before school | 658 |
| `ASBGHRL` | Home resources for learning | 1,375 |
| `ASBHSES` | Home socioeconomic status, parent-reported | 66 |
| `ASBHELA` | Home early literacy activities, parent-reported | 99 |
| `ASDAGE` (`99`) | Student age | 1 |

---

## 3. ETL using SSIS

SSIS is used for ETL.

### Control flow, in order

1. **Convert SAV to CSV** — Execute Process Task.
   Runs the Python converter before the data flow.
   Conversion keeps `999999` literally (`user_missing=True`).
   The CSVs are exact replicas of the `.sav` files.
2. **Load Dim_School** — small data flow.
   Loads the 192 school IDs first, for the Lookup.
3. **Main Data Flow Task** — the main pipeline below.
4. **Log Audit Counts** — Execute SQL Task, last.
   Inserts loaded and rejected counts into `Audit_LoadLog`.

<div class="landscape-page">

![SSIS Control Flow, tasks in order after successful run](screenshots/01-ssis-control-flow.png)

*Figure: SSIS Control Flow. Convert SAV to CSV, Load Dim_School (192 schools), Main Data Flow Task, Log Audit Counts.*

</div>

- Project parameters hold all file paths; their default values point at
the local `data-v2` folder and are edited in `Project.params` on
another machine. The package must be opened through the project
(`package-v2.slnx`), not as a lone `.dtsx`: parameters and the project
connection manager live outside the package file.

- Before a rerun, `Reset_Before_SSIS.sql` clears Raw and the audit
tables and resets `Dim_School` to the NVARCHAR shape SSIS expects,
because `Build.sql` rebuilds it as VARCHAR for the star schema.

### Main data flow

**Student chain:**
Flat File Source → Data Conversion → Derived Column → Conditional Split.

- Data Conversion: `ASRREA01`–`05` and `ASDAGE` to `[DT_R8]`.
  `IDSCHOOL` to `[DT_WSTR]` 50. `ASBGSB` is deliberately not converted.
- Derived Column adds `BullyingTier` from `ASBGSB`:
  blank or `999999` → No Score; ≤6 Often; ≤9 Sometimes; ≤11 Rarely;
  otherwise Almost never.
- Conditional Split sends No Score rows to the reject path.
  Default output is the 7,326 scored students.

**Reject path:**
Derived Column adds `RejectReason` → Row Count → `Audit_RejectedRows`.
Rejected rows are stored, not silently dropped.

**School check:**
Row Count → Lookup against `Dim_School`, full cache.
No Match rows go to `Audit_NoMatchSchool` through Union All.
Result: **0 no-match rows**. Every student's school was found.

**Integration:**
Home and teacher files join by Sort + Merge Join on `IDSTUD`.
The school file is integrated by Lookup on `IDSCHOOL`.

**Load:**
OLE DB Destination writes `Fact_StudentWellbeing_Raw`, 7,326 rows.

### SSIS components used

| Component | Purpose |
|---|---|
| Execute Process Task | Convert `.sav` to CSV |
| Execute SQL Task | Log audit counts |
| Flat File Source | Read the 4 staging CSVs |
| Data Conversion | Fix types before transforms |
| Derived Column | `BullyingTier`, `RejectReason` |
| Conditional Split | Separate No Score / No Match |
| Lookup | Validate `IDSCHOOL` against `Dim_School` |
| Sort + Merge Join | Join home and teacher on `IDSTUD` |
| Union All | Recombine No Match sub-paths |
| Row Count | Loaded and rejected counts |
| OLE DB Destination | Load raw and audit tables |

### ETL audit result

| Check | Rows |
|---|---:|
| Students in | 7,979 |
| Rejected, No Score | 653 |
| Loaded to raw | **7,326** |
| Schools in `Dim_School` | 192 |
| No Match school | 0 |

7,979 − 653 = 7,326. The load balances.

<div class="landscape-page">

![SSIS Main Data Flow, row counts after successful run](screenshots/02-ssis-data-flow.png)

*Figure: SSIS Main Data Flow. 7,979 students in, 7,326 loaded to Raw, 653 rejected No Score, 0 No Match school.*

</div>

### Audit tables

| Table | Rows | Contents |
|---|---:|---|
| `Audit_RejectedRows` | 653 | No Score students + `RejectReason` |
| `Audit_NoMatchSchool` | 0 | Students with unknown school |
| `Audit_LoadLog` | 1 row per run | `LoadedRows` 7,326, `RejectedRows` 653, date |

---

## 4. SQL Server and data modeling

SSIS loads raw data. SQL builds the warehouse.
Two scripts, run in this order around SSIS:
`Reset_Before_SSIS.sql` (clear Raw/audit, reset `Dim_School`),
SSIS package, then `Build.sql` in `bi-project-v2`.
`Build.sql` Section 0 destroys and recreates the whole database,
preserving SSIS Raw + audit output through tempdb, then rebuilds
the star schema. Verified 6 Dec 2026: fact insert 7,326 rows,
Section 9 checks passed.

### Build steps in `Build.sql`

1. Stage the school CSV into `Stg_School`, 101 columns.
   Raw has no school columns; the SSIS school step was a Lookup only.
2. Build the four dimension tables.
3. Build the clean fact, joining `Dim_School` for school columns.
4. Drop `Stg_School`.
5. Add the four foreign keys.
6. Run count and average checks.

Every float conversion treats `''`, `'999999'`, and `'999999.0'` as NULL.
`ASDAGE` treats `''`, `'99'`, and `'99.0'` as NULL.
IDs are normalised with a float → int → varchar cast.

### Star schema

One fact table. Four dimension tables. Four foreign keys.

| Table | Rows | Primary key | Role |
|---|---:|---|---|
| `Fact_StudentWellbeing` | 7,326 | `IDSTUD` | Measures + keys, one row per scored student |
| `Dim_School` | 192 | `IDSCHOOL` | School attributes |
| `Dim_Teacher` | 192 | `IDTEACH` | Teacher attributes |
| `Dim_HomeContext` | 7,326 | `IDSTUD` | Home questionnaire |
| `Dim_StudentDemographics` | 7,326 | `IDSTUD` | Gender, age, background |

| Foreign key | From | To |
|---|---|---|
| `FK_Fact_School` | Fact `IDSCHOOL` | `Dim_School` |
| `FK_Fact_Teacher` | Fact `IDTEACH` | `Dim_Teacher` |
| `FK_Fact_Home` | Fact `IDSTUD` | `Dim_HomeContext` |
| `FK_Fact_Demo` | Fact `IDSTUD` | `Dim_StudentDemographics` |

Audit tables sit outside the star:
`Audit_RejectedRows`, `Audit_NoMatchSchool`, `Audit_LoadLog`.
Staging table: `Fact_StudentWellbeing_Raw`.

### Schema relationships

| Fact column | Dimension | Dimension key | Cardinality |
|---|---|---|---|
| `IDSCHOOL` | `Dim_School` | `IDSCHOOL` | Many students → 1 school |
| `IDTEACH` | `Dim_Teacher` | `IDTEACH` | Many students → 1 teacher |
| `IDSTUD` | `Dim_HomeContext` | `IDSTUD` | 1 → 1 |
| `IDSTUD` | `Dim_StudentDemographics` | `IDSTUD` | 1 → 1 |

<div class="landscape-page">

![Star schema diagram, fact table with four dimensions and four foreign keys](screenshots/star-schema-diagram.png)

*Figure: Star schema in bi-project-v2. Fact_StudentWellbeing (7,326 rows, 39 columns) with Dim_School, Dim_Teacher, Dim_HomeContext, and Dim_StudentDemographics. Four foreign keys: FK_Fact_School, FK_Fact_Teacher, FK_Fact_Home, FK_Fact_Demo.*

</div>

### Columns after — clean fact, 39 columns

| # | Column | Type | Source / meaning |
|---|---|---|---|
| 1 | `IDSTUD` | VARCHAR | Student ID, PK |
| 2 | `IDSCHOOL` | VARCHAR | School ID, FK |
| 3 | `IDTEACH` | VARCHAR | Teacher ID, FK |
| 4 | `BullyingScore` | FLOAT | `ASBGSB`, target |
| 5 | `BullyingTier` | VARCHAR | Derived in SSIS |
| 6 | `ReadingScore` | FLOAT | Mean of `ASRREA01`–`05` |
| 7 | `Gender` | VARCHAR | `ASBG01`, 1 / 2 |
| 8 | `Age` | FLOAT | `ASDAGE`, 99 → NULL |
| 9 | `SenseOfBelonging` | FLOAT | `ASBGSSB` |
| 10 | `DisciplineAndSafety` | FLOAT | `ASBGDRL` |
| 11 | `EarlyReadingActivities` | FLOAT | `ASBGERL` |
| 12 | `LikesReading` | FLOAT | `ASBGSLR` |
| 13 | `HomeResourcesForLearning` | FLOAT | `ASBGHRL` |
| 14 | `ConfidentInReading` | FLOAT | `ASBGSCR` |
| 15 | `HomeSES` | FLOAT | `ASBHSES` |
| 16 | `HomeEarlyLiteracy` | FLOAT | `ASBHELA` |
| 17 | `SchoolReadingResources` | FLOAT | `ACBGRRS` |
| 18 | `SchoolEmphasisAcademicSuccess` | FLOAT | `ACBGEAS` |
| 19 | `SchoolDisciplineAndSafety` | FLOAT | `ACBGDAS`, principal-reported |
| 20–26 | `ASBR02A`, `ASBR07C`, `ASBR08F`, `ASBR04`, `ASBG09E`, `ASBG09D`, `ASBG07A` | VARCHAR | Student questionnaire items |
| 27–29 | `ACBG15`, `ACBG08`, `ACBG14B` | VARCHAR | School questionnaire items |
| 30 | `SchoolMean_SenseOfBelonging` | FLOAT | School mean |
| 31 | `Dev_SenseOfBelonging` | FLOAT | Student − school mean |
| 32 | `SchoolMean_DisciplineAndSafety` | FLOAT | School mean |
| 33 | `Dev_DisciplineAndSafety` | FLOAT | Student − school mean |
| 34 | `SchoolMean_ConfidentInReading` | FLOAT | School mean |
| 35 | `Dev_ConfidentInReading` | FLOAT | Student − school mean |
| 36 | `SchoolMean_LikesReading` | FLOAT | School mean |
| 37 | `Dev_LikesReading` | FLOAT | Student − school mean |
| 38 | `SchoolMean_EarlyReadingActivities` | FLOAT | School mean |
| 39 | `Dev_EarlyReadingActivities` | FLOAT | Student − school mean |

School means are computed with window functions, partitioned by school.
There is no school mean of `BullyingScore`. That would leak the target.

### Columns after — dimensions

**`Dim_School`, 27 columns:**
`IDSCHOOL` (PK), `ACBG03A`, `ACBG03B`, `ACBG04`, `ACBG05A`, `ACBG05B`,
`ACBG06A`, `ACBG06B`, `ACBG06C`, `ACBG07A`, `ACBG07B`, `ACBG07C`, `ACBG08`,
`ACBG09`, `ACBG13`, `ACBG14B`, `ACBG15`, `ACBG16`, `ACBG17`, `ACBG18A`,
`ACBG18B`, `ACBG18C`, `ACBG19`, `ACBG20`, `ACBGRRS`, `ACBGEAS`, `ACBGDAS`.

**`Dim_Teacher`, 4 columns:**
`IDTEACH` (PK), `IDCLASS`, `IDSCHOOL`, `NTEACH`.

**`Dim_HomeContext`, 13 columns:**
`IDSTUD` (PK), `ASBH01A`, `ASBH02A`, `ASBH03A`, `ASBH04`, `ASBH05B`,
`ASBH06`, `ASBH09`, `ASBH10`, `ASBH12`, `ASBH13`, `ASBHSES`, `ASBHELA`.

**`Dim_StudentDemographics`, 5 columns:**
`IDSTUD` (PK), `ASBG01`, `ASDAGE`, `ASBG03`, `ASBG04`.

### Before and after, summary

| Stage | Rows | Columns |
|---|---:|---:|
| Student raw | 7,979 | 155 |
| Home raw | 7,979 | 118 |
| Teacher raw | 7,979 | 49 |
| School raw | 192 | 101 |
| Raw staging, scored only | 7,326 | Selected columns |
| Clean fact | **7,326** | **39** |
| Dimensions | 192 / 192 / 7,326 / 7,326 | 27 / 4 / 13 / 5 |

### Sample data — before cleaning

Raw student file, selected columns. IDs are float-formatted.
Missing values are coded `999999.0`, or blank.

| IDSTUD | IDSCHOOL | ASBGSB | ASRREA01 | ASBG01 | ASDAGE | ASBGSSB | ASBGDRL |
|---|---|---:|---:|---:|---:|---:|---:|
| 50010301.0 | 5001.0 | 6.33 | 378.83 | 1.0 | 9.33 | 5.89 | 9.90 |
| 50010302.0 | 5001.0 | 12.57 | 519.79 | 1.0 | 9.33 | 12.85 | 10.22 |
| 50010303.0 | 5001.0 | 9.50 | 482.22 | 1.0 | 9.33 | 8.40 | 9.46 |
| 50010304.0 | 5001.0 | 9.04 | 470.01 | 1.0 | 9.33 | 8.82 | 9.90 |
| 50020201.0 | 5002.0 | 999999.0 / blank | 355.83 | 1.0 | 9.67 | 999999.0 / blank | 999999.0 / blank |

Last row is No Score. It goes to `Audit_RejectedRows`, not the fact.
653 rows like it are rejected. 7,326 rows continue.

Raw school file, selected columns:

| IDSCHOOL | ACBG08 | ACBG15 | ACBG14B | ACBGRRS | ACBGEAS | ACBGDAS |
|---|---:|---:|---:|---:|---:|---:|
| 5001.0 | 1.0 | 15.0 | blank | 8.00 | 11.01 | 9.59 |
| 5002.0 | 1.0 | 11.0 | 2.0 | 9.36 | 10.05 | 8.73 |
| 5003.0 | 2.0 | 7.0 | 1.0 | 8.76 | 11.33 | 9.93 |

### Sample data — after cleaning

Same students, clean fact table. IDs normalised.
`BullyingTier` derived. `ReadingScore` is the mean of five values.
Coded missing values become NULL.

| IDSTUD | IDSCHOOL | IDTEACH | BullyingScore | BullyingTier | ReadingScore | Gender | Age | SenseOfBelonging | DisciplineAndSafety |
|---|---|---|---:|---|---:|---:|---:|---:|---:|
| 50010301 | 5001 | 500101 | 6.33 | Sometimes | 402.85 | 1 | 9.33 | 5.89 | 9.90 |
| 50010302 | 5001 | 500101 | 12.57 | Almost never | 526.60 | 1 | 9.33 | 12.85 | 10.22 |
| 50010303 | 5001 | 500101 | 9.50 | Rarely | 491.93 | 1 | 9.33 | 8.40 | 9.46 |
| 50010304 | 5001 | 500101 | 9.04 | Rarely | 427.75 | 1 | 9.33 | 8.82 | 9.90 |

Dimension samples after cleaning:

`Dim_School`

| IDSCHOOL | ACBG08 | ACBG15 | ACBG14B | SchoolReadingResources | SchoolEmphasisAcademicSuccess | SchoolDisciplineAndSafety |
|---|---|---|---|---:|---:|---:|
| 5001 | 1 | 15 | NULL | 8.00 | 11.01 | 9.59 |
| 5002 | 1 | 11 | 2 | 9.36 | 10.05 | 8.73 |
| 5003 | 2 | 7 | 1 | 8.76 | 11.33 | 9.93 |

`Dim_Teacher`

| IDTEACH | IDCLASS | IDSCHOOL | NTEACH |
|---|---|---|---:|
| 500101 | 500103 | 5001 | 1 |
| 500201 | 500202 | 5002 | 1 |
| 500301 | 500304 | 5003 | 1 |

`Dim_HomeContext`, selected columns:

| IDSTUD | HomeSES `ASBHSES` | HomeEarlyLiteracy `ASBHELA` |
|---|---:|---:|
| 50010301 | 10.35 | 10.77 |
| 50010302 | 9.65 | 12.96 |
| 50010303 | 10.73 | 11.12 |

Cleaning changes, summary:

| Before | After |
|---|---|
| `5001.0` float ID | `5001` clean ID |
| `999999.0` / blank missing | NULL, or row rejected if target missing |
| `ASRREA01`–`05`, five columns | `ReadingScore`, one mean column |
| `ASBGSB` only | `BullyingScore` + derived `BullyingTier` |
| 4 separate files, 423 columns | Star schema, fact 39 columns + 4 dimensions |

### Row snippets — kept or omitted, and why

Not every missing value removes a row.
Only a missing target removes a student.

| Student | Before, snippet | Decision | Reason | After |
|---|---|---|---|---|
| 50010301 | `ASBGSB` 6.33, features present | **Kept** | Target present | Fact row, tier Sometimes |
| 50020201 | `ASBGSB` `999999.0` / blank | **Omitted** | No Score, target missing | `Audit_RejectedRows`, 653 rows like it |
| 50050136 | `ASBGSB` 9.85, `ASBGSSB` missing | **Kept** | Target present, feature missing | Fact row, `SenseOfBelonging` = NULL. 228 such rows |
| 50010304 | `ASBGSB` 9.04, `ASBHSES` missing | **Kept** | Target present, home feature missing | Fact row, `HomeSES` = NULL. 411 such rows |
| — | `IDSCHOOL` not in `Dim_School` | **None omitted** | Lookup found every school | `Audit_NoMatchSchool` = 0 rows |

Column snippets — kept or omitted, and why:

| Column(s) | Decision | Reason |
|---|---|---|
| `ASBGSB` | Kept, renamed | Target: `BullyingScore` + `BullyingTier` |
| `ASRREA01`–`05` | Kept as one | Five plausible values, one `ReadingScore` mean |
| `ASDAGE` value `99` | Value omitted | Coded missing age becomes NULL, row stays |
| Most questionnaire items, 423 raw columns | Omitted | Not needed for the business problem |
| `IDCNTRY`, `WAVE`, language codes | Omitted | Constant / administrative, no analysis value |
| School mean of `BullyingScore` | Never created | Would leak the target into ML features |

### Verification checks

| Check | Expected |
|---|---:|
| `Dim_School` | 192 |
| `Dim_Teacher` | 192 |
| `Dim_HomeContext` | 7,326 |
| `Dim_StudentDemographics` | 7,326 |
| `Fact_StudentWellbeing` | 7,326 |
| Distinct `IDTEACH` in fact | 192 |
| Null `IDTEACH` in fact | 0 |
| Mean `BullyingScore` | 9.67 |
| Mean `ReadingScore` | 382.87 |

### Tier distribution in the clean fact

| Tier | Students | Share | Mean reading |
|---|---:|---:|---:|
| Often | 449 | 6.1% | 331.5 |
| Sometimes | 2,574 | 35.1% | 348.6 |
| Rarely | 1,693 | 23.1% | 412.0 |
| Almost never | 2,610 | 35.6% | 406.6 |
| **Total** | **7,326** | **100%** | **382.87** |

---

## 5. Power BI dashboard

The report connects to the prepared SQL Server data, Import mode.
Model tables: the fact, the four dimensions, and `school_ranking_oof`.
Slicers are bound to dimension tables where applicable.
`GenderLabel` is a calculated column:
`IF(VALUE(Dim_StudentDemographics[ASBG01]) = 1, "Girl", "Boy")`.

### Page 1 — Executive Overview

- KPI cards: Mean Bullying Score, % Often Bullied, Mean Reading.
- Bullying tier breakdown.
- Mean reading by tier.
- Slicers: school, gender, tier.

Headline numbers:

| KPI | Value |
|---|---:|
| Mean Bullying Score | **9.67** |
| % Often Bullied | **6.1%** (449 of 7,326) |
| Mean Reading | **382.87** |

Tier counts: Often 449, Sometimes 2,574, Rarely 1,693, Almost never 2,610.

<div class="landscape-page">

![Power BI Executive Overview page, KPI cards and tier breakdown](screenshots/03-executive-overview.png)

*Figure: Executive Overview. Mean Bullying Score 9.67, % Often Bullied 6.1%, Mean Reading 382.87, tier breakdown, school/gender/tier slicers.*

</div>


### Page 2 — Bullying Drivers

Three scatter charts. One dot per school, 192 dots each.
Y-axis is average `BullyingScore`. Legend splits by `IDSCHOOL`.

1. X: `SchoolMean_DisciplineAndSafety` — strong positive trend.
2. X: `SchoolMean_SenseOfBelonging` — clear positive trend.
3. X: `HomeSES` — weak trend.

School-level correlations with mean bullying score:

| Driver | r |
|---|---:|
| Student-reported discipline and safety, school mean | **0.68** |
| Sense of belonging, school mean | 0.59 |
| Home SES | 0.04 |
| Principal-reported discipline and safety | −0.02 |

Student reports track exposure. Principal reports do not.

<div class="landscape-page">

![Power BI Bullying Drivers page, three scatter charts, one dot per school](screenshots/04-bullying-drivers.png)

*Figure: Bullying Drivers. One dot per school, 192 schools. Discipline and safety school mean r = 0.68, sense of belonging r = 0.59, Home SES r = 0.04.*

</div>

### Page 3 — ML School Prioritization

- Imports `school_ranking_oof.csv` from the ML notebook.
- Table: school, students, actual mean, predicted mean, actual Often rate, Risk Rank.
- Scatter: students vs predicted mean, one dot per school.
- Sorted by Risk Rank. Rank 1 is highest risk.

<div class="landscape-page">

![Power BI ML School Prioritization page, school ranking table and scatter](screenshots/05-ml-prioritization.png)

*Figure: ML School Prioritization. Out-of-fold school ranking by Risk Rank. Rank 1 is school 5157, actual Often rate 74.2%.*

</div>

---

## 6. DAX measures

Raw score columns are never dragged into visuals.
Every KPI is a measure, so aggregation cannot default to Sum.

### Mean Bullying Score

```dax
Mean Bullying Score = AVERAGE(Fact_StudentWellbeing[BullyingScore])
```

Average exposure. Higher means less bullying. Result: 9.67.

### % Often Bullied

```dax
% Often Bullied =
VAR _often =
    CALCULATE(
        COUNTROWS(Fact_StudentWellbeing),
        Fact_StudentWellbeing[BullyingTier] = "Often"
    )
VAR _total = COUNTROWS(Fact_StudentWellbeing)
RETURN
    COALESCE(DIVIDE(_often, _total), 0)
```

Share of students in the Often tier. Formatted as percentage, 6.1%.
`DIVIDE` and `COALESCE` guard against division by zero.

### Mean Reading

```dax
Mean Reading = AVERAGE(Fact_StudentWellbeing[ReadingScore])
```

Average reading score. Result: 382.87.
Used to compare reading across bullying tiers.

### Risk Rank

```dax
Risk Rank =
RANKX(ALL(school_ranking_oof), school_ranking_oof[OOFMeanBullying], , ASC)
```

Calculated column on the ranking table.
Rank 1 = lowest predicted bullying score = highest risk.
`ALL` removes filters, so ranks stay stable under slicers.

### GenderLabel

```dax
GenderLabel =
IF(VALUE(Dim_StudentDemographics[ASBG01]) = 1, "Girl", "Boy")
```

Turns the 1 / 2 code into a readable slicer.


<div class="landscape-page">

![DAX measure in Power BI, formula bar visible](screenshots/06-dax-measure.png)

*Figure: DAX measure % Often Bullied in Power BI. CALCULATE counts Often-tier rows, DIVIDE and COALESCE guard division by zero. Result 6.1%.*

</div>

---

## 7. Machine learning implementation

Notebook: `ml-v3.ipynb`. Input: `fact-v2.csv`, exported from the clean fact.
7,326 rows. `IDTEACH` is a key, not a feature.

### Task

- Regression target: `BullyingScore`.
- Classification target: `BullyingTier`, focus on the Often class.
- Deployed use: **rank schools, not label students.**

### Features

33 features: 23 base features + 10 school features.
School features are the five school means and five deviations
from Section 4. No school mean of the target. No leakage.

Two versions are compared:

- **V1:** 33 features, no reading score.
- **V2:** V1 + `ReadingScore`, one column.

### Model

Decision Tree, for both tasks.
Readable rules and feature importance matter for intervention.

| Setting | Regressor | Classifier |
|---|---|---|
| Max depth | 7 | 7 |
| Min samples per leaf | 5 | 5 |
| Criterion | `absolute_error` | — |
| Class weight | — | Often = 2 |
| Threshold | — | 0.5 |

Split: 80/20 train/test, plus 5-fold cross-validation.
GroupKFold by school tests performance on unseen schools.

### Results

Baseline MAE, predicting the mean: **2.213**.

| Model | Test MAE | RMSE |
|---|---:|---:|
| V1, no reading | **1.434** | 2.157 |
| V2, with reading | 1.439 | 2.159 |

Reading adds almost nothing. V2 − V1 = +0.005 MAE.
The model works before reading results exist. That is the point.

| Validation | MAE |
|---|---:|
| 5-fold CV, V1 | 1.472 |
| 5-fold CV, V2 | 1.461 |
| GroupKFold, unseen schools | 1.656 |
| Out-of-fold, all students | 1.472, R² 0.243 |

Depth sweep, CV MAE: depth 3 = 1.611, 5 = 1.515, 7 = **1.472**,
9 = 1.488, 12 = 1.511. Depth 7 is the chosen balance.

### Classifier results

| Model | Accuracy | Often precision | Often recall | Often F1 |
|---|---:|---:|---:|---:|
| V1 | 0.58 | 0.47 | 0.47 | 0.47 |
| V2 | 0.58 | 0.53 | 0.47 | 0.49 |
| Dummy, majority tier | 0.356 | — | — | — |

Often recall is 0.47, below the 0.65 aim.
The classifier is not deployment-ready for labelling students.
It is used only as a school-ranking signal. This is stated plainly.

### What drives the prediction

Grouped permutation importance:

| Feature group | Importance |
|---|---:|
| Discipline and safety | **0.437** |
| Early reading activities | 0.274 |
| Sense of belonging | 0.193 |

Impurity importance agrees: discipline and safety first, 0.395.

### School ranking, out-of-fold

Out-of-fold means each school is predicted by a model
that never trained on that school.

- Correlation, predicted vs actual school mean: **0.92**.
- Correlation, classifier Often probability vs actual Often rate: 0.814.
- Top 20% of ranked schools capture **193 of 449** Often students, 43.0%.

Highest-risk school, rank 1:

| School | Students | Actual mean | Predicted mean | Actual Often rate |
|---|---:|---:|---:|---:|
| 5157 | 31 | 5.494 | 6.087 | 0.742 |

Output file: `school_ranking_oof.csv`, 192 schools.
It feeds Page 3 of the dashboard.

<div class="landscape-page">

<div class="landscape-page">

![Notebook: model training and metrics](screenshots/07-notebook-metrics.png)

*Figure: Decision Tree training and evaluation in ml-v3.ipynb. Regressor MAE and classifier Often metrics.*

</div>


*Figure: Decision Tree training and evaluation in ml-v3.ipynb. Regressor MAE and classifier Often metrics.*

</div>

<div class="landscape-page">

![MAE comparison: baseline vs V1 vs V2](screenshots/chart_mae_comparison.png)

*Figure: MAE comparison. Baseline predicting the mean 2.213, V1 without reading 1.434, V2 with reading 1.439. Reading adds almost nothing.*

</div>

<div class="landscape-page">

![Permutation importance](screenshots/chart_permutation_importance.png)

*Figure: Grouped permutation importance. Discipline and safety 0.437, early reading activities 0.274, sense of belonging 0.193.*

</div>


### Top 10 highest-risk schools, out-of-fold ranking

| Rank | School | Students | Actual mean | Predicted mean | Actual Often rate |
|---:|---|---:|---:|---:|---:|
| 1 | 5157 | 31 | 5.49 | 6.09 | 0.742 |
| 2 | 5097 | 32 | 5.75 | 6.50 | 0.344 |
| 3 | 5128 | 44 | 6.05 | 7.07 | 0.341 |
| 4 | 5104 | 19 | 7.49 | 7.18 | 0.105 |
| 5 | 5161 | 67 | 6.89 | 7.21 | 0.254 |
| 6 | 5080 | 40 | 7.00 | 7.32 | 0.100 |
| 7 | 5022 | 60 | 7.64 | 7.37 | 0.200 |
| 8 | 5188 | 14 | 6.93 | 7.38 | 0.143 |
| 9 | 5065 | 5 | 6.96 | 7.45 | 0.400 |
| 10 | 5062 | 10 | 8.44 | 7.58 | 0.000 |

Full ranking: `school_ranking_oof.csv`, 192 schools.

---

## 8. Business insights and recommendations

### Findings

1. **Exposure is concentrated.** 449 students, 6.1%, are Often bullied.
   The top fifth of schools holds 43% of them.
2. **Discipline and safety is the strongest signal.**
   School-level r = 0.68. Top ML predictor.
3. **Belonging matters.** School-level r = 0.59.
4. **Home SES is weak at school level.** r = 0.04.
   Targeting by poverty alone would miss the risk.
5. **Principal reports do not track exposure.** r = −0.02.
   Student reports must be collected directly.
6. **Reading tracks bullying, but does not predict it well.**
   Mean reading: Often 331.5, Sometimes 348.6,
   Rarely 412.0, Almost never 406.6.
   Adding reading barely changes MAE.
7. **The ranking works out-of-sample.** Correlation 0.92,
   even though individual classification is weak.

### Recommendations

1. Send counsellor visits by Risk Rank, starting at rank 1.
2. Fund discipline-and-safety and belonging programmes first.
   They are the measurable drivers.
3. Survey students directly each term. Do not rely on principal reports.
4. Re-rank after each survey wave. Track mean score and Often rate.
5. Use the model to prioritise schools only.
   Never label an individual student from this model.
6. Investigate the highest-risk schools on site before intervening.
   The data shows where, not why.

---

## 9. Project steps, end to end

| Step | Work | Output |
|---|---|---|
| 1 | Choose domain problem: bullying intervention targeting | Business problem |
| 2 | Download PIRLS 2021 Egypt `.sav` files | 4 original datasets |
| 3 | Profile data: rows, columns, missing codes, target | Data quality findings |
| 4 | Convert `.sav` to exact CSV replicas | 4 staging CSVs |
| 5 | Build SSIS project, parameters, connection managers | SSIS package |
| 6 | Student chain: conversion, tier, split | Scored / rejected split |
| 7 | Reject and No Match audit paths | Audit tables |
| 8 | Lookup school, merge join home and teacher | Raw load, 7,326 rows |
| 9 | Log audit counts | `Audit_LoadLog` |
| 10 | Build star schema with `Build.sql` | Fact + 4 dimensions, 4 FKs |
| 11 | Verify counts and averages | 192 / 192 / 7,326, 9.67 / 382.87 |
| 12 | Export clean fact | `fact-v2.csv` |
| 13 | Train and compare ML models | V1 / V2 results |
| 14 | Out-of-fold school ranking | `school_ranking_oof.csv` |
| 15 | Build Power BI model, DAX, 3 pages | `.pbix` dashboard |
| 16 | Write report, pack 6 deliverables | Submission folder |

Every step is pushed to GitHub after completion.

### Submission folder contents

| Folder | File | Size |
|---|---|---:|
| `SSIS package/` | `Package.dtsx` + `.slnx`, `.dtproj`, `Project.params`, `.conmgr` | 3,218,282 bytes package |
| `SQL scripts/` | `Reset_Before_SSIS.sql`, `Build.sql` | 39-column fact, 4 FKs |
| `Power BI dashboard/` | `power-bi-dashboard-v2.pbix` | 998,812 bytes |
| `ML notebook/` | `ml-v3.ipynb`, `fact-v2.csv` | 35,465 / 2,533,226 bytes |
| `Original datasets/` | 4 `.sav`, `csv/`, `sav-to-csv.py`, `link.txt` | 8,442,285 bytes `.sav` |
| `PDF report/` | This report | PDF |

---

## 10. Limitations

- One survey year, 2021. No trend over time.
- Schools are anonymised. Ranking uses IDs, not names.
- 653 students have no bullying score and are excluded.
- Correlation is not causation. Drivers are signals, not proof.
- Often recall is 0.47. Individual classification is weak.
- No transaction date exists, so incremental load does not apply.
  Each run is a full reload with audit counts.
- Reading plausible values are averaged, standard PIRLS practice,
  but measurement error remains.

---

## Appendix A — Submission pack list

| # | File | Location in repo |
|---|---|---|
| 1 | `Package.dtsx` + project files | `submissions/SSIS package/` |
| 2 | `Reset_Before_SSIS.sql`, `Build.sql` | `submissions/SQL scripts/` |
| 3 | `power-bi-dashboard-v2.pbix` | `submissions/Power BI dashboard/` |
| 4 | `ml-v3.ipynb` (+ `fact-v2.csv` input) | `submissions/ML notebook/` |
| 5 | 4 `.sav` + `csv/` + `sav-to-csv.py` + `link.txt` | `submissions/Original datasets/` |
| 6 | This report, PDF | `submissions/PDF report/` |

## Appendix B — Numbers to know

| Number | Value |
|---|---|
| Students raw / loaded / rejected | 7,979 / 7,326 / 653 |
| Schools / teachers | 192 / 192 |
| Mean bullying score | 9.67 |
| % Often bullied | 6.1%, 449 students |
| Mean reading | 382.87 |
| Fact columns / foreign keys | 39 / 4 |
| V1 MAE / V2 MAE / baseline | 1.434 / 1.439 / 2.213 |
| Often recall | 0.47 |
| Ranking correlation | 0.92 |
| Rank 1 school | 5157, Often rate 0.742 |

## References

1. IEA, PIRLS 2021 International Database. pirls2021.org/data
2. PIRLS 2021 User Guide, International Database.
3. Microsoft documentation: SSIS, SQL Server, Power BI, DAX.
4. scikit-learn documentation: Decision Tree, cross-validation, GroupKFold.
