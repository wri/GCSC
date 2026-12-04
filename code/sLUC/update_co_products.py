"""Rebuild the cocoa, oil palm and soy co-product sLUC CSVs from primary CO2e tables."""
import argparse
import csv
import os
import shutil
from decimal import Decimal
from pathlib import Path
from tempfile import TemporaryDirectory

CROPS = {"cocoa": "COCO", "oilp": "OILP", "soyb": "SOYB"}
PRODUCT_FIELDS = ["co_product", "functional_unit", "allocation_ratio"]


def product_definitions(table):
    """Keep the published names, units, multipliers and product order."""
    definitions = {}
    with table.open(encoding="utf-8-sig", newline="") as source:
        for row in csv.DictReader(source):
            name, unit, ratio = (row[column] for column in PRODUCT_FIELDS)
            if not name or not unit or not Decimal(ratio).is_finite() or Decimal(ratio) <= 0:
                raise ValueError(f"Invalid product definition in {table}: {name!r}")
            if definitions.setdefault(name, (unit, ratio)) != (unit, ratio):
                raise ValueError(f"Conflicting definition for {name} in {table}")
    if not definitions:
        raise ValueError(f"No product definitions in {table}")
    return definitions


def write_table(primary, output, code, level, definitions):
    products = [(name, unit, ratio, Decimal(ratio)) for name, (unit, ratio) in definitions.items()]
    with primary.open(encoding="utf-8-sig", newline="") as source, output.open(
        "x", encoding="utf-8", newline=""
    ) as target:
        reader = csv.DictReader(source)
        columns = reader.fieldnames or []
        identifiers = [f"GID_{n}" for n in range(level + 1)]
        years = [c[3:] for c in columns if c.startswith("EF_") and c[3:].isdigit()]
        metrics = [f"{metric}_{year}" for metric in ("LD", "production", "EF") for year in years]
        if not years or columns != identifiers + ["crop_type"] + metrics:
            raise ValueError(f"Unexpected primary table schema in {primary}")
        writer = csv.writer(target, lineterminator="\n")
        writer.writerow(identifiers + ["crop_type"] + [f"{code}_{c}" for c in metrics]
                        + PRODUCT_FIELDS + [f"co_product_EF_{year}" for year in years])
        seen = set()
        for row in reader:
            location = tuple(row[c] for c in identifiers)
            if not all(location) or location in seen or row["crop_type"] != code:
                raise ValueError(f"Invalid or duplicate jurisdiction {location} in {primary}")
            seen.add(location)
            base = [row[c] for c in columns]
            values = [row[f"EF_{year}"] for year in years]
            factors = [None if value in ("", "NA", "NaN") else Decimal(value) for value in values]
            for name, unit, ratio, multiplier in products:
                scaled = [original if factor is None else format(factor * multiplier, "f")
                          for original, factor in zip(values, factors)]
                writer.writerow(base + [name, unit, ratio] + scaled)
        if not seen:
            raise ValueError(f"No primary crop records in {primary}")
    return len(seen) * len(products)


def rebuild(data_dir):
    data_dir = Path(data_dir).resolve(strict=True)
    destination = data_dir / "co_products_sLUC"
    primary_root = data_dir / "sLUC_emission_factors"
    counts = {}
    with TemporaryDirectory(prefix=".co-product-build-", dir=data_dir.parent) as temporary:
        stage = Path(temporary)
        backups = stage / "previous"
        backups.mkdir()
        for stem, code in CROPS.items():
            reference = product_definitions(destination / f"{stem}_co_products_adm0.csv")
            for level, folder in enumerate(("admin0", "adm1", "adm2")):
                name = f"{stem}_co_products_adm{level}.csv"
                existing = destination / name
                definitions = product_definitions(existing)
                if definitions != reference:
                    raise ValueError(f"Product definitions differ across levels for {stem}")
                primary = (primary_root / f"deforestation_emission_factors_{folder}"
                           / "individual_commodities_CO2e" / f"EF_ADM{level}_{code}_CO2e.csv")
                counts[name] = write_table(primary, stage / name, code, level, definitions)
                shutil.copyfile(existing, backups / name)
        replaced = []
        try:
            for name in counts:
                os.replace(stage / name, destination / name)
                replaced.append(name)
        except OSError:
            for name in reversed(replaced):
                os.replace(backups / name, destination / name)
            raise
    return counts


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, default=Path(__file__).resolve().parents[2] / "data")
    args = parser.parse_args()
    for filename, rows in rebuild(args.data_dir).items():
        print(f"{filename}: {rows:,} rows")
