import pandas as pd

stu = pd.read_csv("pirls2021_egypt_student.csv")
home = pd.read_csv("pirls2021_egypt_home.csv")

print("ASBGSB = 999999:", int((stu["ASBGSB"] == 999999).sum()))
print("ASBGSB blank:", int(stu["ASBGSB"].isna().sum()))
print("ASBGSB in-scale:", int(((stu["ASBGSB"] >= 3) & (stu["ASBGSB"] <= 13)).sum()))

old_blanks = {
    "ASBGSSB": 745, "ASBGDRL": 881, "ASBGSCR": 998,
    "ASBGSLR": 695, "ASBGERL": 776, "ASDAGE": 1,
    "ASBGHRL": 1390, "ASBHSES": 495, "ASBHELA": 530,
}
for col, old in old_blanks.items():
    df = home if col in home.columns else stu
    new = int(df[col].isna().sum())
    print(col, "blank now:", new, "| old:", old, "| dropped by:", old - new)