# Train five regression models on Indian house listings and compare them.
# Run from the project folder:  Rscript R/train.R

source("R/features.R")
source("R/models.R")

r2 <- function(y, p) 1 - sum((y - p)^2) / sum((y - mean(y))^2)

set.seed(42)
houses <- add_features(read.csv("data/houses.csv"))
houses$log_price <- log(houses$price_lakh)
test_rows <- sample(nrow(houses), round(0.2 * nrow(houses)))
train <- houses[-test_rows, ]
test <- houses[test_rows, ]
fold <- sample(rep(1:5, length.out = nrow(train)))

dir.create("models", showWarnings = FALSE)
results <- list()
fitted <- list()

for (id in names(MODELS)) {
  spec <- MODELS[[id]]
  cv <- sapply(1:5, function(k) {
    model <- spec$fit(train[fold != k, ])
    held_out <- train[fold == k, ]
    r2(held_out$log_price, spec$predict(model, held_out))
  })
  model <- spec$fit(train)
  p_log <- spec$predict(model, test)
  y <- test$price_lakh
  p <- exp(p_log)
  results[[id]] <- list(
    id = id, name = spec$name,
    cv_r2 = round(mean(cv), 4),
    test_r2 = round(r2(test$log_price, p_log), 4),
    test_mae_lakh = round(mean(abs(y - p)), 1),
    test_error_pct = round(median(abs(y - p) / y) * 100, 1),
    within_25_pct = round(mean(abs(y - p) / y <= 0.25) * 100)
  )
  fitted[[id]] <- model
  saveRDS(model, file.path("models", paste0(id, ".rds")))
  with(results[[id]], cat(sprintf(
    "%-18s cv R2 %.3f | test R2 %.3f | MAE %.1f lakh | typical error %.1f%% | within 25%%: %d%%\n",
    name, cv_r2, test_r2, test_mae_lakh, test_error_pct, within_25_pct)))
}

# The winner is picked on cross-validation, never on the test set.
best <- names(which.max(sapply(results, `[[`, "cv_r2")))

# Importance: how much R2 falls when one input of the test set is shuffled.
# Columns that carry the same information are shuffled together.
groups <- list(location = c("latitude", "longitude", "city"), area = c("square_feet", "log_area"),
               bhk = "bhk", listed_by = "listed_by", status = "status", sale = "sale", rera = "rera")
score <- function(d) r2(d$log_price, MODELS[[best]]$predict(fitted[[best]], d))
drop <- sapply(groups, function(cols) mean(replicate(5, {
  shuffled <- test
  shuffled[cols] <- shuffled[sample(nrow(test)), cols]
  score(test) - score(shuffled)
})))
drop <- sort(drop, decreasing = TRUE)

baseline <- median(train$price_lakh)
meta <- list(
  best_model = best,
  r_version = as.character(getRversion()),
  train_rows = nrow(train),
  test_rows = nrow(test),
  baseline_mae_lakh = round(mean(abs(test$price_lakh - baseline)), 1),
  baseline_error_pct = round(median(abs(test$price_lakh - baseline) / test$price_lakh) * 100, 1),
  price_min_lakh = min(houses$price_lakh),
  price_max_lakh = max(houses$price_lakh),
  models = unname(results),
  feature_importance = data.frame(feature = names(drop), r2_drop = round(unname(drop), 4))
)
jsonlite::write_json(meta, "models/metrics.json", auto_unbox = TRUE, pretty = TRUE, digits = NA)
cat("\nBest by cross-validation:", best, "\n")
