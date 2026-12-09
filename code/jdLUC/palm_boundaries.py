"""Compare the complete archived GADM intersection, independent of its carbon statistics."""
import argparse
from pathlib import Path

import numpy as np
import pandas as pd
import pyogrio
import shapely
from shapely import STRtree


def audit(boundaries, output):
    output.mkdir(parents=True, exist_ok=True)
    frame = pyogrio.read_dataframe(boundaries, columns=["key", "GID_0", "GID_1", "GID_2", "MERGE_SRC"])
    frame = frame.sort_values("key").reset_index(drop=True)
    assert frame.key.is_unique and frame.crs.to_epsg() == 4326
    geometries = np.asarray(frame.geometry)
    if shapely.is_empty(geometries).any() or shapely.is_missing(geometries).any():
        raise ValueError("Boundary with missing geometry")
    invalid = ~shapely.is_valid(geometries)
    pd.DataFrame({"key": frame.key[invalid], "reason": shapely.is_valid_reason(geometries[invalid])}).to_csv(
        output / "invalid_boundaries.csv", index=False)
    geometries[invalid] = shapely.make_valid(geometries[invalid])
    canonical = pd.Series(shapely.to_wkb(shapely.normalize(geometries)))
    representative = frame.key.groupby(canonical, sort=False).transform("first")
    keep = frame.key.eq(representative).to_numpy()
    copies = pd.DataFrame({"copy": frame.key[~keep], "keep": representative[~keep]})
    shapes = geometries[keep]
    keys = frame.key.to_numpy()[keep]
    index = STRtree(shapes)
    pairs = []
    for start in range(0, len(shapes), 2000):
        left, right = index.query(shapes[start:start+2000])
        left += start
        candidates = left < right
        left, right = left[candidates], right[candidates]
        interiors = shapely.relate_pattern(shapes[left], shapes[right], "2********")
        left, right = left[interiors], right[interiors]
        if len(left):
            equal = shapely.equals(shapes[left], shapes[right])
            parts = shapely.intersection(shapes[left], shapes[right])
            for a, b, same, part in zip(left, right, equal, parts):
                pairs.append((keys[a], keys[b], bool(same), part.area, *part.bounds))
    pd.DataFrame(pairs, columns=["key_a", "key_b", "equal", "square_degrees", "west", "south", "east", "north"]).to_csv(
        output / "intersections.csv", index=False)
    # A boundary can be equal even when it contains extra collinear vertices.
    parents = dict(zip(copies["copy"], copies["keep"]))
    def root(key):
        while key in parents:
            key = parents[key]
        return key
    for a, b, equal, *_ in pairs:
        if equal:
            a, b = sorted((root(a), root(b)))
            if a != b:
                parents[b] = a
    matches = pd.DataFrame(sorted((key, root(key)) for key in parents), columns=["copy", "keep"])
    metadata = frame.set_index("key")
    for column in ("GID_0", "GID_1", "GID_2"):
        if not matches["copy"].map(metadata[column]).fillna("").equals(
                matches["keep"].map(metadata[column]).fillna("").rename("copy")):
            raise ValueError("Equal polygons with different administrative assignments: " + column)
    matches.to_csv(output / "identical_boundaries.csv", index=False)
    print(f"{len(frame)} boundaries, {len(matches)} surplus equal polygons, "
          f"{sum(not row[2] for row in pairs)} pairs with unequal overlapping interiors", flush=True)



def correct_overlaps(frame, spatial):
    intersections = pd.read_csv(spatial / "intersections.csv")
    if len(intersections) and not intersections["equal"].all():
        raise ValueError("Unequal overlapping interiors require pixel-level intersection statistics before release")
    matches = pd.read_csv(spatial / "identical_boundaries.csv").set_index("copy")["keep"]
    group = frame.key.map(matches).fillna(frame.key)
    values = ["area__ha"] + [column for column in frame if column.startswith("LD_")]
    repeated = frame.loc[group.duplicated(keep=False), values]
    extremes = repeated.groupby(group.loc[repeated.index]).agg(["min", "max"])
    small, large = (extremes.xs(s, axis=1, level=1).to_numpy() for s in ("min", "max"))
    if not np.allclose(small, large, atol=1e-8, rtol=1e-10):
        raise ValueError("Identical boundaries have conflicting measured hectares or emissions")
    print(f"{group.duplicated().sum()} measured duplicate records removed")
    return frame.loc[~group.duplicated()].copy()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("boundaries", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    audit(args.boundaries, args.output)
