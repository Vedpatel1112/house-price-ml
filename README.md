# House Price Predictor (R)

Predicts the median house price for any spot in California. Five regression models in R, a [plumber](https://www.rplumber.io) API, a map-based frontend, and a Postman test collection.

The Python version is on the `main` branch. Both have the same API and frontend.

![Screenshot](docs/screenshot.png)

## Results

Trained on 16,512 districts, tested on 4,128 the models never saw.

| Model | R function | CV R² | Test R² | Mean error | RMSE |
|---|---|---|---|---|---|
| Linear Regression | `lm` | 0.552 | 0.621 | $53,447 | $73,000 |
| Ridge Regression | `glmnet` | 0.552 | 0.621 | $53,427 | $73,005 |
| Decision Tree | `rpart` | 0.734 | 0.755 | $39,575 | $58,622 |
| Random Forest | `ranger` | 0.822 | 0.824 | $31,590 | $49,689 |
| **Gradient Boosting** | `gbm` | **0.844** | **0.844** | **$30,399** | **$46,776** |

Always guessing the median price is off by $91,006 on average. The default model is chosen by 5-fold cross-validation on the training set, not by its test score.

## Run it

- **Windows:** double-click `run.bat`. It installs R too if you don't have it.

Or install [R](https://cran.r-project.org) yourself and use one of these:

- **RStudio:** open `run.R`, choose Session > Set Working Directory > To Source File Location, then click **Source**
- **Terminal:** `Rscript run.R`

The first run installs the packages it needs. The app opens at http://127.0.0.1:8000 and the API docs are at http://127.0.0.1:8000/__docs__/

The trained models are included. To train them again: `Rscript R/train.R` (takes a minute or two)

## API

| Method | Path | What it does |
|---|---|---|
| GET | `/api/health` | Check that the API is up |
| GET | `/api/models` | Models, scores and feature importance |
| POST | `/api/predict` | Price from one model |
| POST | `/api/compare` | Price from all five models |
| GET | `/api/area` | Typical values near a location |
| GET | `/api/districts` | Points for the map |

## Test with Postman

Start the app, import `postman/house-price-api.postman_collection.json` into Postman, and choose **Run**. There are 19 requests with 49 checks. From a terminal:

```bash
npx newman run postman/house-price-api.postman_collection.json
```

## Project layout

```
R/features.R        feature code shared by training and the API
R/models.R          the five models
R/train.R           training and comparison
backend/plumber.R   the API
frontend/           single-page UI, served by the API
models/             trained models and metrics.json
postman/            API tests
run.R, run.bat      start the app
```

## Limits

- Prices are from the 1990 US census, not today.
- The census capped prices at $500,001, so estimates never go above that.
- Each row is a district median, not a single house.

Data: California housing (Pace and Barry, 1997), in the version from [ageron/handson-ml2](https://github.com/ageron/handson-ml2).
