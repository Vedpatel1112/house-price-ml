# House Price Predictor

Predicts the median house price for any spot in California, using five regression models behind a FastAPI backend and a map-based frontend. The API is tested with a Postman collection.

![Screenshot](docs/screenshot.png)

## Results

Trained on 16,512 districts, tested on 4,128 the models never saw.

| Model | CV R² | Test R² | Mean error | RMSE |
|---|---|---|---|---|
| Linear Regression | 0.620 | 0.590 | $52,205 | $73,303 |
| Ridge Regression | 0.621 | 0.590 | $52,211 | $73,309 |
| Decision Tree | 0.741 | 0.743 | $37,839 | $58,064 |
| Random Forest | 0.822 | 0.822 | $31,084 | $48,356 |
| **Gradient Boosting** | **0.843** | **0.847** | **$29,148** | **$44,718** |

Always guessing the median price is off by $87,404 on average. The default model is chosen by 5-fold cross-validation on the training set, not by its test score.

## Run it

Needs Python 3.12 or newer.

**Windows:** double-click `run.bat`. The first time, it installs Python if it is missing and sets everything up. Then it opens the app in your browser.

**Any system:**

```bash
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
uvicorn backend.app:app --reload
```

- App: http://127.0.0.1:8000
- API docs: http://127.0.0.1:8000/docs

The trained models are included. To train them again: `python -m ml.train`

## API

| Method | Path | What it does |
|---|---|---|
| GET | `/api/health` | Check that the API is up |
| GET | `/api/models` | Models, scores and feature importance |
| POST | `/api/predict` | Price from one model |
| POST | `/api/compare` | Price from all five models |
| GET | `/api/area` | Typical values near a location |
| GET | `/api/districts` | Points for the map |

```bash
curl -X POST http://127.0.0.1:8000/api/predict \
  -H "Content-Type: application/json" \
  -d '{"model": "random_forest", "latitude": 37.77, "longitude": -122.42,
       "median_income": 5, "housing_median_age": 30, "rooms_per_household": 5.5,
       "bedrooms_per_household": 1.1, "people_per_household": 2.8}'
```

`median_income` is in tens of thousands of dollars, so 5 means $50,000.

## Test with Postman

1. Start the backend.
2. In Postman, choose **Import** and select `postman/house-price-api.postman_collection.json`.
3. Open the collection and choose **Run**.

There are 19 requests with 49 checks, covering every model and bad input. From a terminal:

```bash
npx newman run postman/house-price-api.postman_collection.json
```

## Project layout

```
ml/         feature code and training script
models/     trained models and metrics.json
backend/    FastAPI app
frontend/   single-page UI, served by the backend
postman/    API tests
data/       California housing dataset
```

## Limits

- Prices are from the 1990 US census, not today.
- The census capped prices at $500,001, so estimates never go above that.
- Each row is a district median, not a single house.

Data: California housing (Pace and Barry, 1997), in the version from [ageron/handson-ml2](https://github.com/ageron/handson-ml2).
