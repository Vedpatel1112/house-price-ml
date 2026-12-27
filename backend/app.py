"""House price API. Run from the project root:  uvicorn backend.app:app --reload"""
import json
from enum import Enum
from pathlib import Path
from typing import Literal

import joblib
import numpy as np
import pandas as pd
from fastapi import FastAPI, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel, ConfigDict, Field

from ml.features import FEATURES, NUMERIC, TARGET, add_ratios

ROOT = Path(__file__).resolve().parent.parent
META = json.loads((ROOT / "models" / "metrics.json").read_text())
MODELS = {m["id"]: joblib.load(ROOT / "models" / f"{m['id']}.joblib") for m in META["models"]}
INFO = {m["id"]: m for m in META["models"]}
# One row per request, so starting worker threads would only slow it down.
MODELS["random_forest"].named_steps["model"].set_params(n_jobs=1)

DISTRICTS = add_ratios(pd.read_csv(ROOT / "data" / "housing.csv"))
LATLON = DISTRICTS[["latitude", "longitude"]].to_numpy()
MAP_POINTS = (
    DISTRICTS.sample(9000, random_state=1)[["longitude", "latitude", TARGET]]
    .round(3).to_numpy().tolist()
)

ModelId = Enum("ModelId", {m: m for m in MODELS}, type=str)
app = FastAPI(title="House Price Predictor", version="1.0.0")


class House(BaseModel):
    model_config = ConfigDict(extra="forbid")

    latitude: float = Field(ge=32.5, le=42.0, examples=[37.77])
    longitude: float = Field(ge=-124.5, le=-114.0, examples=[-122.42])
    median_income: float = Field(gt=0, le=15, description="In tens of thousands of dollars", examples=[5.0])
    housing_median_age: float = Field(ge=1, le=52, description="Years", examples=[30])
    rooms_per_household: float = Field(ge=1, le=15, examples=[5.5])
    bedrooms_per_household: float = Field(ge=0.3, le=6, examples=[1.1])
    people_per_household: float = Field(ge=1, le=10, examples=[2.8])
    ocean_proximity: Literal["<1H OCEAN", "INLAND", "NEAR OCEAN", "NEAR BAY", "ISLAND"] | None = Field(
        default=None, description="Taken from the nearest known district when left out"
    )


class PredictRequest(House):
    model: ModelId = ModelId(META["best_model"])


def km_to_districts(lat: float, lon: float) -> np.ndarray:
    dy = (LATLON[:, 0] - lat) * 111.0
    dx = (LATLON[:, 1] - lon) * 111.0 * np.cos(np.radians(lat))
    return np.hypot(dx, dy)


def to_frame(house: House) -> tuple[pd.DataFrame, dict]:
    row = {f: getattr(house, f) for f in FEATURES}
    km = km_to_districts(house.latitude, house.longitude)
    nearest = int(km.argmin())
    if row["ocean_proximity"] is None:
        row["ocean_proximity"] = DISTRICTS["ocean_proximity"].iat[nearest]
    context = {
        "ocean_proximity": row["ocean_proximity"],
        "nearest_district_km": round(float(km[nearest]), 1),
    }
    return pd.DataFrame([row], columns=FEATURES), context


def predict_one(model_id: str, frame: pd.DataFrame) -> dict:
    raw = float(MODELS[model_id].predict(frame)[0])
    # Linear models can go below zero or far past any price in the data.
    price = min(max(raw, META["target_min"]), META["target_max"])
    return {
        "model": model_id,
        "model_name": INFO[model_id]["name"],
        "price": round(price),
        "typical_error": INFO[model_id]["test_mae"],
        "limited_to_data_range": price != raw,
    }


@app.get("/api/health")
def health():
    return {"status": "ok", "models_loaded": len(MODELS)}


@app.get("/api/models")
def models():
    return META


@app.post("/api/predict")
def predict(req: PredictRequest):
    frame, context = to_frame(req)
    return predict_one(req.model.value, frame) | context


@app.post("/api/compare")
def compare(house: House):
    frame, context = to_frame(house)
    return {"predictions": [predict_one(m, frame) for m in MODELS]} | context


@app.get("/api/area")
def area(
    latitude: float = Query(ge=32.5, le=42.0),
    longitude: float = Query(ge=-124.5, le=-114.0),
):
    """Median values of the 15 nearest districts, used to pre-fill the form."""
    km = km_to_districts(latitude, longitude)
    idx = np.argsort(km)[:15]
    near = DISTRICTS.iloc[idx]
    fields = [f for f in NUMERIC if f not in ("latitude", "longitude")]
    return {
        "typical": {f: round(float(near[f].median()), 2) for f in fields},
        "actual_median_price": round(float(near[TARGET].median())),
        "nearest_district_km": round(float(km[idx[0]]), 1),
    }


@app.get("/api/districts")
def districts():
    return {"columns": ["longitude", "latitude", "price"], "points": MAP_POINTS}


@app.get("/", include_in_schema=False)
def home():
    return FileResponse(ROOT / "frontend" / "index.html")
