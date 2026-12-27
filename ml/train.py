"""Train five regression models on the California housing data and compare them.

Run from the project root:  python -m ml.train
"""
import json
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
import sklearn
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import HistGradientBoostingRegressor, RandomForestRegressor
from sklearn.impute import SimpleImputer
from sklearn.inspection import permutation_importance
from sklearn.linear_model import LinearRegression, Ridge
from sklearn.metrics import mean_absolute_error, r2_score, root_mean_squared_error
from sklearn.model_selection import KFold, cross_val_score, train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler
from sklearn.tree import DecisionTreeRegressor

from ml.features import CATEGORICAL, FEATURES, NUMERIC, TARGET, add_ratios

ROOT = Path(__file__).resolve().parent.parent
SEED = 42

MODELS = {
    "linear_regression": ("Linear Regression", LinearRegression()),
    "ridge": ("Ridge Regression", Ridge(alpha=1.0)),
    "decision_tree": (
        "Decision Tree",
        DecisionTreeRegressor(max_depth=12, min_samples_leaf=10, random_state=SEED),
    ),
    "random_forest": (
        "Random Forest",
        RandomForestRegressor(
            n_estimators=120, min_samples_leaf=3, max_features=0.5,
            n_jobs=-1, random_state=SEED,
        ),
    ),
    "gradient_boosting": (
        "Gradient Boosting",
        HistGradientBoostingRegressor(
            max_iter=400, learning_rate=0.07, max_leaf_nodes=31, random_state=SEED,
        ),
    ),
}


def build_pipeline(estimator) -> Pipeline:
    numeric = Pipeline([
        ("fill_missing", SimpleImputer(strategy="median")),
        ("scale", StandardScaler()),
    ])
    prep = ColumnTransformer([
        ("num", numeric, NUMERIC),
        ("cat", OneHotEncoder(handle_unknown="ignore", sparse_output=False), CATEGORICAL),
    ])
    return Pipeline([("prep", prep), ("model", estimator)])


def main() -> None:
    df = add_ratios(pd.read_csv(ROOT / "data" / "housing.csv"))
    X, y = df[FEATURES], df[TARGET]
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=SEED
    )
    folds = KFold(n_splits=5, shuffle=True, random_state=SEED)

    out = ROOT / "models"
    out.mkdir(exist_ok=True)
    results, fitted = [], {}

    for key, (label, estimator) in MODELS.items():
        pipe = build_pipeline(estimator)
        cv = cross_val_score(pipe, X_train, y_train, cv=folds, scoring="r2")
        pipe.fit(X_train, y_train)
        pred = pipe.predict(X_test)
        row = {
            "id": key,
            "name": label,
            "cv_r2": round(float(cv.mean()), 4),
            "test_r2": round(float(r2_score(y_test, pred)), 4),
            "test_mae": round(float(mean_absolute_error(y_test, pred))),
            "test_rmse": round(float(root_mean_squared_error(y_test, pred))),
        }
        results.append(row)
        fitted[key] = pipe
        joblib.dump(pipe, out / f"{key}.joblib", compress=3)
        print(f"{label:20} cv R2 {row['cv_r2']:.3f} | test R2 {row['test_r2']:.3f} "
              f"| MAE ${row['test_mae']:,} | RMSE ${row['test_rmse']:,}")

    # The winner is picked on cross-validation, never on the test set.
    best = max(results, key=lambda r: r["cv_r2"])["id"]
    imp = permutation_importance(
        fitted[best], X_test, y_test, n_repeats=5, random_state=SEED
    )
    importance = sorted(
        ({"feature": f, "r2_drop": round(float(v), 4)}
         for f, v in zip(FEATURES, imp.importances_mean)),
        key=lambda d: -d["r2_drop"],
    )

    baseline = float(np.abs(y_test - y_train.median()).mean())
    meta = {
        "best_model": best,
        "sklearn_version": sklearn.__version__,
        "train_rows": len(X_train),
        "test_rows": len(X_test),
        "baseline_mae": round(baseline),
        "target_min": float(y.min()),
        "target_max": float(y.max()),
        "models": results,
        "feature_importance": importance,
    }
    (out / "metrics.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(f"\nBest by cross-validation: {best}  (always guessing the median: MAE ${baseline:,.0f})")


if __name__ == "__main__":
    main()
