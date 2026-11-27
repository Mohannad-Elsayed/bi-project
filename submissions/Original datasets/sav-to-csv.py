import os
import pyreadstat

files = {
    "ASGEGYR5.sav": "pirls2021_egypt_student.csv",
    "ASHEGYR5.sav": "pirls2021_egypt_home.csv",
    "ASTEGYR5.sav": "pirls2021_egypt_teacher.csv",
    "ACGEGYR5.sav": "pirls2021_egypt_school.csv",
}

for sav, csv in files.items():
    if os.path.exists(csv) and os.path.getmtime(csv) >= os.path.getmtime(sav):
        print(f"{csv} already up to date, skipping", flush=True)
        continue
    print(f"Reading {sav}...", flush=True)
    df, meta = pyreadstat.read_sav(sav, user_missing=True)
    df.to_csv(csv, index=False)
    print(sav, df.shape, flush=True)