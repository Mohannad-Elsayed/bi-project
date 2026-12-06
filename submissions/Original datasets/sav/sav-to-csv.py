"""Convert the original PIRLS 2021 Egypt SPSS (.sav) files to staging CSVs.

Coversheet workflow: original datasets -> this script -> SSIS ETL.
SSIS cannot read .sav files directly, so the SSIS Control Flow runs
this script first (Execute Process Task), then reads the CSVs.

user_missing=True is essential: it keeps coded missing values
literally as 999999.0 in the CSVs, exact replicas of the .sav files.
Without it, pyreadstat turns them into blank/NaN and the SSIS
No Score split (653 rows) and the SQL NULL handling would be wrong.
"""
import os
import pyreadstat

# Original .sav file -> staging CSV read by the SSIS Flat File Sources.
files = {
    "ASGEGYR5.sav": "pirls2021_egypt_student.csv",   # student, 7,979 x 155
    "ASHEGYR5.sav": "pirls2021_egypt_home.csv",      # home,    7,979 x 118
    "ASTEGYR5.sav": "pirls2021_egypt_teacher.csv",   # teacher, 7,979 x 49
    "ACGEGYR5.sav": "pirls2021_egypt_school.csv",    # school,    192 x 101
}

for sav, csv in files.items():
    # Skip-if-up-to-date: keeps the SSIS demo run fast on reruns.
    if os.path.exists(csv) and os.path.getmtime(csv) >= os.path.getmtime(sav):
        print(f"{csv} already up to date, skipping", flush=True)
        continue
    print(f"Reading {sav}...", flush=True)
    df, meta = pyreadstat.read_sav(sav, user_missing=True)
    df.to_csv(csv, index=False)
    print(sav, df.shape, flush=True)
