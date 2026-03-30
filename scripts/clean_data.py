import pandas as pd
import os

DATA_DIR = os.path.join(os.path.dirname(__file__), '..', 'data')

print("Loading raw CSVs...")

offenses = pd.read_csv(
    os.path.join(DATA_DIR, 'LAPD_NIBRS_Offenses_Dataset_2024_to_2025_20260328.csv'),
    dtype=str
)

victims = pd.read_csv(
    os.path.join(DATA_DIR, 'LAPD_NIBRS_Victims_Dataset.csv'),
    dtype=str
)

print(f"  Offenses: {len(offenses):,} rows, {len(offenses.columns)} columns")
print(f"  Victims:  {len(victims):,} rows, {len(victims.columns)} columns")


# ── Offenses ──────────────────────────────────────────────────

print("\nCleaning Offenses...")

offenses = offenses.apply(lambda col: col.str.strip() if col.dtype == 'object' else col)
offenses.replace('', pd.NA, inplace=True)

offenses['Date Rptd'] = pd.to_datetime(offenses['Date Rptd'], format='mixed', dayfirst=False).dt.date
offenses['Date OCC'] = pd.to_datetime(offenses['Date OCC'], format='mixed', dayfirst=False).dt.date

offenses['Time OCC'] = pd.to_numeric(offenses['Time OCC'], errors='coerce').astype('Int64')
offenses['AREA'] = pd.to_numeric(offenses['AREA'], errors='coerce').astype('Int64')
offenses['RPT Dist No'] = pd.to_numeric(offenses['RPT Dist No'], errors='coerce').astype('Int64')
offenses['TotalOffenseCount'] = pd.to_numeric(offenses['TotalOffenseCount'], errors='coerce').astype('Int64')
offenses['TotalVictimCount'] = pd.to_numeric(offenses['TotalVictimCount'], errors='coerce').astype('Int64')

flag_columns = [
    'Victim Shot', 'Domestic Violence Crime', 'Hate Crime',
    'Gang-related Crime', 'Transit-related Crime',
    'Homeless-Victim Crime', 'Homeless-Suspect Crime', 'Homeless-Arrestee Crime'
]
for col in flag_columns:
    offenses[col] = offenses[col].map({'Yes': 1, 'No': 0}).fillna(0).astype(int)

before = len(offenses)
offenses.dropna(subset=['UniqueNIBRNo'], inplace=True)
dropped = before - len(offenses)
if dropped:
    print(f"  Dropped {dropped} rows with missing UniqueNIBRNo")

before = len(offenses)
offenses.drop_duplicates(subset=['UniqueNIBRNo'], inplace=True)
dropped = before - len(offenses)
if dropped:
    print(f"  Dropped {dropped} duplicate UniqueNIBRNo rows")

offenses.rename(columns={
    'Date Rptd':              'DateReported',
    'Date OCC':               'DateOccurred',
    'Time OCC':               'TimeOccurred',
    'AREA':                   'AreaID',
    'AREA NAME':              'AreaName',
    'RPT Dist No':            'RptDistNo',
    'Group':                  'CrimeGroup',
    'NIBR Code':              'NIBRCode',
    'NIBR Description':       'NIBRDescription',
    'Crime Against':          'CrimeAgainst',
    'Premise Cd':             'PremiseCd',
    'Premise Desc':           'PremiseDesc',
    'Weapon Used Cd':         'WeaponUsedCd',
    'Weapon Desc':            'WeaponDesc',
    'Status':                 'StatusCd',
    'Status Desc':            'StatusDesc',
    'Victim Shot':            'VictimShot',
    'Domestic Violence Crime':'DomesticViolence',
    'Hate Crime':             'HateCrime',
    'Gang-related Crime':     'GangRelated',
    'Transit-related Crime':  'TransitRelated',
    'Homeless-Victim Crime':  'HomelessVictim',
    'Homeless-Suspect Crime': 'HomelessSuspect',
    'Homeless-Arrestee Crime':'HomelessArrestee',
}, inplace=True)

offenses.drop(columns=['AreaName'], inplace=True)

print(f"  Offenses clean: {len(offenses):,} rows")


# ── Victims ───────────────────────────────────────────────────

print("\nCleaning Victims...")

victims = victims.apply(lambda col: col.str.strip() if col.dtype == 'object' else col)
victims.replace('', pd.NA, inplace=True)

victims['Date Rptd'] = pd.to_datetime(victims['Date Rptd'], format='mixed', dayfirst=False).dt.date
victims['Date OCC'] = pd.to_datetime(victims['Date OCC'], format='mixed', dayfirst=False).dt.date

victims['Time OCC'] = pd.to_numeric(victims['Time OCC'], errors='coerce').astype('Int64')
victims['AREA'] = pd.to_numeric(victims['AREA'], errors='coerce').astype('Int64')
victims['RPT Dist No'] = pd.to_numeric(victims['RPT Dist No'], errors='coerce').astype('Int64')
victims['TotalVictimCount'] = pd.to_numeric(victims['TotalVictimCount'], errors='coerce').astype('Int64')
victims['Vict Age'] = pd.to_numeric(victims['Vict Age'], errors='coerce').astype('Int64')

victims['Victim Shot'] = victims['Victim Shot'].map({'Yes': 1, 'No': 0}).fillna(0).astype(int)

before = len(victims)
victims.dropna(subset=['UniqueVictimNo'], inplace=True)
dropped = before - len(victims)
if dropped:
    print(f"  Dropped {dropped} rows with missing UniqueVictimNo")

before = len(victims)
victims.drop_duplicates(subset=['UniqueVictimNo'], inplace=True)
dropped = before - len(victims)
if dropped:
    print(f"  Dropped {dropped} duplicate UniqueVictimNo rows")

victims.rename(columns={
    'Date Rptd':        'DateReported',
    'Date OCC':         'DateOccurred',
    'Time OCC':         'TimeOccurred',
    'AREA':             'AreaID',
    'AREA NAME':        'AreaName',
    'RPT Dist No':      'RptDistNo',
    'Vict Age':         'VictAge',
    'Vict Sex':         'VictSex',
    'Vict Descent':     'VictDescent',
    'Victim Type':      'VictimType',
    'Victim Shot':      'VictimShot',
    'Status':           'StatusCd',
    'Status Desc':      'StatusDesc',
}, inplace=True)

victims.drop(columns=['AreaName'], inplace=True)

print(f"  Victims clean: {len(victims):,} rows")


# ── Verification ──────────────────────────────────────────────

print("\n── Verification ──")

print(f"\nOffenses date range: {offenses['DateOccurred'].min()} to {offenses['DateOccurred'].max()}")
print(f"Victims date range:  {victims['DateOccurred'].min()} to {victims['DateOccurred'].max()}")

print(f"\nOffenses NULL dates: {offenses['DateOccurred'].isna().sum()}")
print(f"Victims NULL dates:  {victims['DateOccurred'].isna().sum()}")

print(f"\nOffenses flag columns (should be 0s and 1s only):")
for col in ['VictimShot', 'DomesticViolence', 'HateCrime', 'GangRelated']:
    print(f"  {col}: {sorted(offenses[col].unique())}")

print(f"\nVictims — VictSex values: {sorted(victims['VictSex'].dropna().unique())}")
print(f"Victims — VictimType values: {sorted(victims['VictimType'].dropna().unique())}")
print(f"Victims — NULL ages: {victims['VictAge'].isna().sum():,} "
      f"({victims['VictAge'].isna().mean()*100:.1f}%)")


# ── Save ──────────────────────────────────────────────────────

offenses_out = os.path.join(DATA_DIR, 'Offenses_Clean.csv')
victims_out = os.path.join(DATA_DIR, 'Victims_Clean.csv')

offenses = offenses[[
    'UniqueNIBRNo', 'CaseNo', 'DateReported', 'DateOccurred', 'TimeOccurred',
    'AreaID', 'RptDistNo', 'TotalOffenseCount', 'CrimeGroup', 'NIBRCode',
    'NIBRDescription', 'CrimeAgainst', 'PremiseCd', 'PremiseDesc',
    'WeaponUsedCd', 'WeaponDesc', 'StatusCd', 'StatusDesc', 'TotalVictimCount',
    'VictimShot', 'DomesticViolence', 'HateCrime', 'GangRelated',
    'TransitRelated', 'HomelessVictim', 'HomelessSuspect', 'HomelessArrestee'
]]

victims = victims[[
    'UniqueVictimNo', 'CaseNo', 'DateReported', 'DateOccurred', 'TimeOccurred',
    'AreaID', 'RptDistNo', 'TotalVictimCount', 'VictAge', 'VictSex',
    'VictDescent', 'VictimType', 'VictimShot', 'StatusCd', 'StatusDesc'
]]

offenses.to_csv(offenses_out, index=False, encoding='utf-8-sig', sep='\t')
victims.to_csv(victims_out, index=False, encoding='utf-8-sig', sep='\t')

print(f"\n── Saved ──")
print(f"  {offenses_out}")
print(f"  {victims_out}")
