"""Prepare district crop hectares and discounted emissions for the three R calculations."""
import argparse
import csv
import gzip
import io
from pathlib import Path
from tempfile import TemporaryFile

import numpy as np
import pandas as pd
import pyogrio

IDS = ["GID_0", "GID_1", "GID_2"]
GASES = {"CO2e": "all_gases", "CO2": "CO2", "CH4": "CH4", "N2O": "N2O"}
YEARS = range(2020, 2025)
PREFIX = {"COCO": "COCO_GHA_CIV", "OILP": "OILP", "SOYB": "SOYB_SA"}
SOY_COUNTRIES = {"ARG", "BOL", "BRA", "PRY", "URY"}


def published(folder, crop):
    return pd.read_csv(folder / f"jdLUC_{PREFIX[crop]}_admin2.csv")


def district_ids(frame):
    for col in IDS:
        frame[col] = frame[col].astype("string").str.strip().replace("", pd.NA)
    if frame.GID_0.isna().any():
        raise ValueError("Country missing")
    frame[IDS[1:]] = frame[IDS[1:]].fillna("ALL")
    return frame


def load_stats(path, columns):
    if path.suffix.lower() == ".xlsx":
        # The original workbook stores one tab-delimited record per Excel row.
        from openpyxl import load_workbook
        book = load_workbook(path, read_only=True, data_only=True)
        try:
            with TemporaryFile(mode="w+", encoding="utf-8", newline="") as stream:
                for row in book.active.values:
                    if len(row) != 1 or not isinstance(row[0], str):
                        raise ValueError("Expected one tab-delimited string per row")
                    stream.write(row[0] + "\n")
                stream.seek(0)
                return pd.read_csv(stream, sep="\t", usecols=columns)
        finally:
            book.close()
    with path.open(encoding="utf-8-sig", newline="") as stream:
        header = stream.readline()
        separator = "\t" if "\t" in header else ","
        # Some GeoTrellis deliveries quote the whole TSV record as one field.
        if separator == "\t" and len(next(csv.reader([header], delimiter="\t"))) == 1:
            stream.seek(0)
            with TemporaryFile(mode="w+", encoding="utf-8", newline="") as unwrapped:
                for fields in csv.reader(stream, delimiter="\t"):
                    if len(fields) != 1:
                        raise ValueError("Mixed GeoTrellis record formats")
                    unwrapped.write(fields[0] + "\n")
                unwrapped.seek(0)
                return pd.read_csv(unwrapped, sep="\t", usecols=columns)
    return pd.read_csv(path, sep=separator, usecols=columns)


def feature_stats(boundary, stats, years):
    raw_names = {gas: [f"gfw_forest_carbon_gross_emissions_{source}_{y}__Mg_CO2e"
                       for y in range(min(years)-19, max(years)+1)] for gas, source in GASES.items()}
    cols = ["feature__id", "area__ha"] + sum(raw_names.values(), [])
    raw = load_stats(stats, cols)
    if raw[cols].isna().any().any() or (raw.area__ha < 0).any():
        raise ValueError("Missing feature measurement or negative hectares")
    features = raw[["feature__id", "area__ha"]].rename(columns={"feature__id": "key"}).copy()
    weights = (2 * np.arange(1, 21) - 1) / 400
    for gas, names in raw_names.items():
        values = raw[names].to_numpy()
        for y in years:
            pos = y - min(years)
            features[f"LD_{y}_{gas}"] = (values[:, pos:pos+20] * weights).sum(axis=1)
    fields = pyogrio.read_info(boundary)["fields"]
    key = next(name for name in fields if name.lower() == "key")
    ids = pyogrio.read_dataframe(boundary, columns=[key, *IDS], read_geometry=False).rename(columns={key: "key"})
    result = features.merge(ids, on="key", how="left", validate="one_to_one", indicator=True)
    if not result["_merge"].eq("both").all():
        raise ValueError("Statistics without a corresponding boundary")
    print(f"{len(ids)} boundary records, {len(result)} measured feature records")
    return district_ids(result.drop(columns="_merge"))


def sum_features(frame):
    columns = ["area__ha"] + [col for col in frame if col.startswith("LD_")]
    return frame.groupby(IDS, as_index=False)[columns].sum().loc[lambda f: f.area__ha.gt(0)]


def fixed_yields(crop, reference, source=None):
    if source:
        frame = district_ids(pd.read_csv(source).query("commodity == @crop").copy())
        frame = frame.loc[frame.yield_mt_ha.gt(0), IDS + ["yield_mt_ha"]]
    elif crop == "SOYB":
        rows = reference.loc[reference.gas_type.eq("CO2e") & reference.area__ha.gt(0)].copy()
        rows["yield_mt_ha"] = rows.production_mt / rows.area__ha
        # One fixed district yield across all reporting years. Prefer the median
        # ratio to limit the influence of rounding in a single published record.
        frame = rows.groupby(IDS, as_index=False).yield_mt_ha.median()
    else:
        frame = reference[IDS + ["yield_mt_ha"]].copy()
    if frame.duplicated(IDS).any():
        raise ValueError("Multiple yields for one district")
    return frame


def district_table(crop, reference, archive=None, spatial=None, source=None, before=False):
    if crop == "SOYB" and archive is None:
        reference = district_ids(reference)
        keys = IDS + ["year"]
        if (reference.groupby(keys).size() != len(GASES)).any():
            raise ValueError("Incomplete soy reference gas rows")
        exposures = reference[keys + ["area__ha", "production_mt"]].drop_duplicates()
        if exposures.duplicated(keys).any():
            raise ValueError("Different land area or production across gas rows")
        emissions = reference.pivot(index=keys, columns="gas_type", values="LD_emissions").add_prefix("LD_")
        district = exposures.drop(columns="production_mt").merge(emissions, on=keys, validate="one_to_one")
    elif crop == "SOYB":
        stack = []
        for y in YEARS:
            boundary = archive / f"soy_{y}_intersect" / f"soy_{y}_intersect.dbf"
            frame = feature_stats(boundary, archive / f"GHG_emissions_soy_{y}.csv", [y])
            frame = sum_features(frame.loc[frame.GID_0.isin(SOY_COUNTRIES)]).assign(year=y)
            stack.append(frame.rename(columns={f"LD_{y}_{gas}": f"LD_{gas}" for gas in GASES}))
        district = pd.concat(stack, ignore_index=True)
    else:
        if crop == "COCO":
            frame = feature_stats(archive / "Cocoa_gadm_065_30m.dbf", archive / "cocoa_geotrellis.csv", YEARS)
            frame = frame.loc[frame.GID_0.isin(["GHA", "CIV"])]
        else:
            frame = feature_stats(archive / "palm_erase_intersect_250813.dbf", archive / "oilp_geotrellis.xlsx", YEARS)
            if not before:
                from palm_boundaries import correct_overlaps
                frame = correct_overlaps(frame, spatial)
        district = sum_features(frame)
    yields = fixed_yields(crop, reference, source)
    return district.merge(yields, on=IDS, how="left", validate="many_to_one")


def save(frame, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    frame = frame.sort_values(IDS + (["year"] if "year" in frame else []))
    with path.open("wb") as file, gzip.GzipFile(fileobj=file, filename="", mode="wb", mtime=0) as z:
        with io.TextIOWrapper(z, encoding="utf-8", newline="") as text:
            frame.to_csv(text, index=False, lineterminator="\n", float_format="%.16g")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("crop", choices=list(PREFIX))
    parser.add_argument("baseline", type=Path, help="original nine released CSVs")
    parser.add_argument("output", type=Path, help="prepared .csv.gz")
    parser.add_argument("--archive", type=Path, help="crop-specific original inputs; optional for soy")
    parser.add_argument("--yield-file", type=Path, help="optional original yield_area_gadm2_spam20v2.csv")
    parser.add_argument("--spatial", type=Path, help="directory written by palm_boundaries.py")
    parser.add_argument("--before-overlap", action="store_true", help="diagnostic oil palm run before deduplication")
    args = parser.parse_args()
    if args.crop != "SOYB" and args.archive is None:
        parser.error("static crops require --archive")
    if args.crop == "OILP" and not args.before_overlap and args.spatial is None:
        parser.error("oil palm requires --spatial")
    save(district_table(args.crop, published(args.baseline, args.crop), args.archive, args.spatial,
                        args.yield_file, args.before_overlap), args.output)
