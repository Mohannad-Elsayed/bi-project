import pyreadstat

files = {
    "ASGEGYR5.sav": "pirls2021_egypt_student.csv",
    "ASHEGYR5.sav": "pirls2021_egypt_home.csv",
    "ASTEGYR5.sav": "pirls2021_egypt_teacher.csv",
    "ACGEGYR5.sav": "pirls2021_egypt_school.csv",
}

for sav, csv in files.items():
    df, meta = pyreadstat.read_sav(sav, user_missing=True)
    df.to_csv(csv, index=False)
    print(sav, df.shape)