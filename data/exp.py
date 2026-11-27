import pyreadstat
import pandas as pd

files = {
    "student": "ASGEGYR5.sav",
    "home": "ASHEGYR5.sav",
    "teacher": "ASTEGYR5.sav",
    "school": "ACGEGYR5.sav",
}

for name, sav in files.items():
    print(f"\n=== {name}: {sav} ===")
    df, meta = pyreadstat.read_sav(sav)
    print(f"Rows: {len(df):,}  Columns: {len(df.columns)}")
    print("First columns:", list(df.columns[:10]))
    if name == "student":
        print("ASBGSB present:", "ASBGSB" in df.columns)
        if "ASBGSB" in df.columns:
            print(df["ASBGSB"].describe())
    out = f"pirls2021_egypt_{name}.csv"
    df.to_csv(out, index=False)
    print(f"Saved: {out}")
