# Train five regression models on the California housing data and compare them.
# Run from the project folder:  Rscript R/train.R

source("R/features.R")
source("R/models.R")

r2 <- function(y, p) 1 - sum((y - p)^2) / sum((y - mean(y))^2)

# Missing bedroom counts are filled with the median of the training rows only.
fill_missing <- function(d, medians) {
  for (f in NUMERIC) d[[f]][is.na(d[[f]])] <- medians[[f]]
  d
}
medians_of <- function(d) lapply(d[NUMERIC], median, na.rm = TRUE)

set.seed(42)
districts <- load_districts()
test_rows <- sample(nrow(districts), round(0.2 * nrow(districts)))
train_raw <- districts[-test_rows, ]
med <- medians_of(train_raw)
train <- fill_missing(train_raw, med)
test <- fill_missing(districts[test_rows, ], med)
fold <- sample(rep(1:5, length.out = nrow(train_raw)))

dir.create("models", showWarnings = FALSE)
results <- list()
fitted <- list()

for (id in names(MODELS)) {
  spec <- MODELS[[id]]
  cv <- sapply(1:5, function(k) {
    m <- medians_of(train_raw[fold != k, ])
    held_out <- fill_missing(train_raw[fold == k, ], m)
    model <- spec$fit(fill_missing(train_raw[fold != k, ], m))
    r2(held_out[[TARGET]], spec$predict(model, held_out))
  })
  model <- spec$fit(train)
  p <- spec$predict(model, test)
  y <- test[[TARGET]]
  row <- list(id = id, name = spec$name,
              cv_r2 = round(mean(cv), 4),
              test_r2 = round(r2(y, p), 4),
              test_mae = round(mean(abs(y - p))),
              test_rmse = round(sqrt(mean((y - p)^2))))
  results[[id]] <- row
  fitted[[id]] <- model
  saveRDS(model, file.path("models", paste0(id, ".rds")))
  cat(sprintf("%-18s cv R2 %.3f | test R2 %.3f | MAE $%s | RMSE $%s\n", spec$name,
              row$cv_r2, row$test_r2, format(row$test_mae, big.mark = ","),
              format(row$test_rmse, big.mark = ",")))
}

# The winner is picked on cross-validation, never on the test set.
best <- names(which.max(sapply(results, `[[`, "cv_r2")))

# Importance: how much R2 falls when one column of the test set is shuffled.
base_r2 <- r2(test[[TARGET]], MODELS[[best]]$predict(fitted[[best]], test))
drop <- sapply(FEATURES, function(f) mean(replicate(5, {
  shuffled <- test
  shuffled[[f]] <- sample(shuffled[[f]])
  base_r2 - r2(test[[TARGET]], MODELS[[best]]$predict(fitted[[best]], shuffled))
})))
drop <- sort(drop, decreasing = TRUE)

meta <- list(
  best_model = best,
  r_version = as.character(getRversion()),
  train_rows = nrow(train),
  test_rows = nrow(test),
  baseline_mae = round(mean(abs(test[[TARGET]] - median(train[[TARGET]])))),
  target_min = min(districts[[TARGET]]),
  target_max = max(districts[[TARGET]]),
  models = unname(results),
  feature_importance = data.frame(feature = names(drop), r2_drop = round(unname(drop), 4))
)
jsonlite::write_json(meta, "models/metrics.json", auto_unbox = TRUE, pretty = TRUE, digits = NA)
cat("\nBest by cross-validation:", best, "\n")
