"""Independently verify released values, district coverage and parent sums with pandas."""
import argparse
from pathlib import Path

import numpy as np
import pandas as pd

IDS = ["GID_0", "GID_1", "GID_2"]
GASES = ["CO2e", "CO2", "CH4", "N2O"]
YEARS = range(2020, 2025)
PREFIX = {"COCO": "COCO_GHA_CIV", "OILP": "OILP", "SOYB": "SOYB_SA"}
AMOUNTS = ["area__ha", "production_mt", "LD_emissions", "EF"]
KEY = ["commodity", "level", *IDS, "year", "gas_type"]


def rounding(series):
    # Legacy files serialize some small values in short scientific notation.
    values = series.to_numpy(dtype=float)
    tol = 5.1e-10 + 5e-9 * np.abs(values)
    if series.dtype == object:
        sci = series.astype("string").str.extract(r"^[0-9]+\.([0-9]+)[Ee](-[0-9]+)$")
        places = sci[0].str.len().astype(float)
        half_unit = 0.5 * 10.0 ** (sci[1].astype(float) - places)
        tol = np.fmax(tol, half_unit.to_numpy(dtype=float) * (1 + 1e-10))
    return tol


def numerically_equal(series, expected, extra=0):
    values = series.to_numpy(dtype=float)
    other = np.asarray(expected, dtype=float)
    return (np.isnan(values) & np.isnan(other)) | (np.abs(values-other) <= rounding(series) + extra)


def assert_values(actual, expected, label, extra=0):
    ok = numerically_equal(actual, expected, extra)
    if not np.all(ok):
        i = np.where(~ok)[0][0]
        raise ValueError(f"{label}: {int((~ok).sum())} mismatches; first {actual.iloc[i]} versus {np.asarray(expected)[i]}")


def long_table(frame, crop):
    if crop == "SOYB":
        return frame.copy()
    dims = [k for k in IDS + ["commodity", "area__ha", "production_mt", "yield_mt_ha"] if k in frame]
    return pd.concat([
        frame[dims].assign(year=y, gas_type=g, LD_emissions=frame[f"LD_{y}_{g}"], EF=frame[f"EF_{y}_{g}"])
        for y in YEARS for g in GASES], ignore_index=True)


def expected_districts(source, crop):
    frame = pd.read_csv(source)
    annual = crop == "SOYB"
    time = ["year"] if annual else []
    known = frame.loc[frame.yield_mt_ha.gt(0)].copy()
    known["tonnes"] = known.yield_mt_ha * known.area__ha
    frame["yield_source"] = np.where(frame.yield_mt_ha.gt(0), "district", "unavailable")
    frame.loc[~frame.yield_mt_ha.gt(0), "yield_mt_ha"] = np.nan
    frame["source_GID"] = frame.GID_2
    for keys, label in [(IDS[:2], "province"), (IDS[:1], "country")]:
        group = keys + time
        donors = known.groupby(group)[["area__ha", "tonnes"]].sum()
        avg = (donors.tonnes / donors.area__ha).rename("donor_yield")
        frame = frame.merge(avg, on=group, how="left", validate="many_to_one")
        use = frame.yield_mt_ha.isna() & frame.donor_yield.notna()
        if label == "province":
            use &= frame.GID_1.ne("ALL")
        frame.loc[use, "yield_mt_ha"] = frame.loc[use, "donor_yield"]
        frame.loc[use, "yield_source"] = label
        frame.loc[use, "source_GID"] = frame.loc[use, keys[-1]]
        frame.drop(columns="donor_yield", inplace=True)
    frame.loc[frame.yield_mt_ha.isna(), "source_GID"] = np.nan
    frame["production_mt"] = frame.area__ha * frame.yield_mt_ha
    flags = frame.loc[frame.yield_source.ne("district")].copy()
    flags["first_year"] = flags.year if annual else min(YEARS)
    flags["last_year"] = flags.year if annual else max(YEARS)
    flags["commodity"] = crop
    emissions = pd.concat([
        frame[IDS + time + ["area__ha", "production_mt"]].assign(
            year=(frame.year if annual else y), gas_type=g,
            LD_emissions=frame[f"LD_{g}" if annual else f"LD_{y}_{g}"])
        for y in ([None] if annual else YEARS) for g in GASES], ignore_index=True)
    return emissions, flags


def totals(districts, keys):
    group = districts.groupby(keys, as_index=False, sort=True, dropna=False)
    sums = group[AMOUNTS[:3]].sum(min_count=1)
    covered = group.production_mt.count().production_mt.eq(group.size()["size"])
    sums.loc[~covered, "production_mt"] = np.nan
    sums["EF"] = sums.LD_emissions / sums.production_mt
    return sums


def read_output(folder, crop, level):
    file = folder / f"jdLUC_{PREFIX[crop]}_admin{level}.csv"
    frame = long_table(pd.read_csv(file, dtype=str), crop)
    frame["year"] = frame.year.astype(int)
    return frame


def verify(inputs, baseline, release, audit):
    audit.mkdir(parents=True, exist_ok=True)
    comparisons, expected_flags, counts = [], [], []
    for crop in PREFIX:
        expected, flags = expected_districts(inputs / f"{crop}.csv.gz", crop)
        expected_flags.append(flags)
        released_districts = read_output(release, crop, 2)
        for col in AMOUNTS:
            released_districts[col + "_rounding"] = rounding(released_districts[col])
            released_districts[col] = released_districts[col].astype(float)
        for level in range(3):
            keys = IDS[:level+1] + ["year", "gas_type"]
            old, new = [read_output(folder, crop, level) for folder in (baseline, release)]
            for source in (old, new):
                if source.duplicated(keys).any() or source[keys].isna().any().any():
                    raise ValueError(f"Duplicate or missing key in {crop} ADM{level}")
            for detail, label in [(expected, "district inputs"), (released_districts, "released district sums")]:
                calc = totals(detail, keys).set_index(keys).sort_index()
                actual = new.set_index(keys).sort_index()
                if not actual.index.equals(calc.index):
                    raise ValueError(f"{crop} ADM{level} {label}: coverage differs")
                allowance = dict.fromkeys(AMOUNTS, 0)
                if label == "released district sums":
                    for col in AMOUNTS[:3]:
                        allowance[col] = detail.groupby(keys)[col + "_rounding"].sum().to_numpy()
                    allowance["EF"] = ((allowance["LD_emissions"] + calc.EF.abs() * allowance["production_mt"]) /
                                       (calc.production_mt - allowance["production_mt"])).to_numpy()
                for col in AMOUNTS:
                    assert_values(actual[col], calc[col], f"{crop} ADM{level} {label}: {col}", allowance[col])
            tonnes = new.production_mt.astype(float)
            hectares = new.area__ha.astype(float)
            ratio = new.LD_emissions.astype(float) / tonnes
            error = (rounding(new.LD_emissions) + ratio.abs() * rounding(new.production_mt)) / (tonnes - rounding(new.production_mt))
            assert_values(new.EF, ratio, "EF arithmetic", error.to_numpy())
            if "yield_mt_ha" in new:
                yield_ratio = tonnes / hectares
                error = (rounding(new.production_mt) + yield_ratio.abs() * rounding(new.area__ha)) / (hectares - rounding(new.area__ha))
                assert_values(new.yield_mt_ha, yield_ratio, "effective yield", error.to_numpy())
            joined = old[keys+AMOUNTS].merge(new[keys+AMOUNTS], on=keys, how="outer",
                                             suffixes=("_published", "_proposed"), indicator=True, validate="one_to_one")
            joined["status"] = joined.pop("_merge").astype(str).map(
                {"left_only": "removed", "right_only": "added", "both": "unchanged"})
            both = joined.status.eq("unchanged")
            equal = numerically_equal(joined.EF_published, joined.EF_proposed)
            joined.loc[both & ~equal, "status"] = "changed"
            for name in IDS[level+1:]:
                joined[name] = ""
            joined["commodity"], joined["level"] = crop, level
            comparisons.append(joined)
            counts.append({"commodity": crop, "level": level, "published_factors": len(old),
                           "proposed_positions": len(new), "unavailable": new.EF.isna().sum(),
                           **joined.status.value_counts().to_dict()})
    flags = pd.read_csv(release / "yield_estimates.csv")
    flag_keys = ["commodity", *IDS, "first_year", "last_year"]
    wanted = pd.concat(expected_flags).set_index(flag_keys).sort_index()
    actual = flags.set_index(flag_keys).sort_index()
    if not actual.index.equals(wanted.index):
        raise ValueError("Estimated-yield coverage differs")
    for col in ["yield_source", "source_GID"]:
        if not actual[col].fillna("").eq(wanted[col].fillna("")).all():
            raise ValueError("Yield geography differs: " + col)
    for col in ["yield_mt_ha", "area__ha", "production_mt"]:
        assert_values(actual[col], wanted[col], col)
    all_rows = pd.concat(comparisons, ignore_index=True)
    for col in AMOUNTS:
        for stage in ("published", "proposed"):
            field = col + "_" + stage
            all_rows[field] = pd.to_numeric(all_rows[field])
        all_rows[col + "_change"] = all_rows[col + "_proposed"] - all_rows[col + "_published"]
    all_rows = all_rows.sort_values(KEY)
    all_rows[KEY + ["status"] + [k for k in all_rows if k not in KEY + ["status"]]].to_csv(
        audit / "factor_comparison.csv.gz", index=False)
    counts = pd.DataFrame(counts).fillna(0)
    counts.to_csv(audit / "coverage.csv", index=False)
    print(counts.to_string(index=False))
    return all_rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("inputs", "baseline", "release", "audit"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    verify(args.inputs, args.baseline, args.release, args.audit)
