"""Shared by training and the API, so both build features the same way."""
import pandas as pd

NUMERIC = [
    "latitude",
    "longitude",
    "median_income",
    "housing_median_age",
    "rooms_per_household",
    "bedrooms_per_household",
    "people_per_household",
]
CATEGORICAL = ["ocean_proximity"]
FEATURES = NUMERIC + CATEGORICAL
TARGET = "median_house_value"


def add_ratios(df: pd.DataFrame) -> pd.DataFrame:
    """Turn district totals into per-household averages."""
    df = df.copy()
    df["rooms_per_household"] = df["total_rooms"] / df["households"]
    df["bedrooms_per_household"] = df["total_bedrooms"] / df["households"]
    df["people_per_household"] = df["population"] / df["households"]
    return df
