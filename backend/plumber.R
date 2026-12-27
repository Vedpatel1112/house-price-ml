# House price API. Start it from the project folder with:  Rscript run.R

# plumber runs this file from inside backend/, so paths start one level up.
ROOT <- if (dir.exists("models")) "." else ".."
source(file.path(ROOT, "R/features.R"))
source(file.path(ROOT, "R/models.R"))

META_JSON <- paste(readLines(file.path(ROOT, "models/metrics.json")), collapse = "\n")
META <- jsonlite::fromJSON(META_JSON, simplifyVector = FALSE)
INFO <- setNames(META$models, sapply(META$models, `[[`, "id"))
FITTED <- lapply(setNames(names(INFO), names(INFO)),
                 function(id) readRDS(file.path(ROOT, "models", paste0(id, ".rds"))))

DISTRICTS <- load_districts(file.path(ROOT, "data/housing.csv"))
HOME_PAGE <- paste(readLines(file.path(ROOT, "frontend/index.html"), encoding = "UTF-8", warn = FALSE), collapse = "\n")
set.seed(1)
MAP_POINTS <- unname(as.matrix(
  DISTRICTS[sample(nrow(DISTRICTS), 9000), c("longitude", "latitude", TARGET)]
))

LIMITS <- list(
  latitude = c(32.5, 42), longitude = c(-124.5, -114), median_income = c(0.1, 15),
  housing_median_age = c(1, 52), rooms_per_household = c(1, 15),
  bedrooms_per_household = c(0.3, 6), people_per_household = c(1, 10)
)

# Hand request bodies over as plain text, so broken JSON gets our own 422 answer.
plumber::register_parser("plain_body", function(...) function(value, ...) rawToChar(value),
                         regex = ".*")

# ---- Input checks ----------------------------------------------------------

problem <- function(field, msg, where = "body") list(loc = c(where, field), msg = msg)

check_number <- function(field, value, where = "body") {
  lim <- LIMITS[[field]]
  if (is.null(value)) return(problem(field, "Field required", where))
  if (!is.numeric(value) || length(value) != 1 || is.na(value))
    return(problem(field, "Input should be a number", where))
  if (value < lim[1] || value > lim[2])
    return(problem(field, sprintf("Input should be between %s and %s", lim[1], lim[2]), where))
  NULL
}

invalid <- function(res, problems) {
  res$status <- 422
  list(detail = unname(problems))
}

# Returns list(house, model) or list(problems).
read_house <- function(req, allow_model) {
  body <- tryCatch(jsonlite::fromJSON(req$body, simplifyVector = FALSE),
                   error = function(e) NULL)
  if (!is.list(body) || is.null(names(body)))
    return(list(problems = list(problem("json", "Body should be a JSON object"))))

  problems <- Filter(Negate(is.null), lapply(NUMERIC, function(f) check_number(f, body[[f]])))
  known <- c(FEATURES, if (allow_model) "model")
  for (f in setdiff(names(body), known))
    problems <- c(problems, list(problem(f, "Unknown field")))

  one_of <- function(field, options) {
    v <- body[[field]]
    if (!is.null(v) && !(is.character(v) && length(v) == 1 && v %in% options))
      problems <<- c(problems, list(problem(field, paste("Input should be one of:", paste(options, collapse = ", ")))))
  }
  one_of("ocean_proximity", OCEAN)
  if (allow_model) one_of("model", names(INFO))
  if (length(problems)) return(list(problems = problems))

  km <- km_to_districts(body$latitude, body$longitude)
  ocean <- body$ocean_proximity
  if (is.null(ocean)) ocean <- as.character(DISTRICTS$ocean_proximity[which.min(km)])
  house <- as.data.frame(body[NUMERIC])
  house$ocean_proximity <- factor(ocean, levels = OCEAN)
  list(house = house,
       model = if (is.null(body$model)) META$best_model else body$model,
       context = list(ocean_proximity = ocean, nearest_district_km = round(min(km), 1)))
}

# ---- Predictions -----------------------------------------------------------

km_to_districts <- function(lat, lon) {
  dy <- (DISTRICTS$latitude - lat) * 111
  dx <- (DISTRICTS$longitude - lon) * 111 * cos(lat * pi / 180)
  sqrt(dx^2 + dy^2)
}

predict_one <- function(id, house) {
  raw <- MODELS[[id]]$predict(FITTED[[id]], house)
  # Linear models can go below zero or far past any price in the data.
  price <- min(max(raw, META$target_min), META$target_max)
  list(model = id, model_name = INFO[[id]]$name, price = round(price),
       typical_error = INFO[[id]]$test_mae, limited_to_data_range = price != raw)
}

# ---- Routes ----------------------------------------------------------------

#* @apiTitle House Price Predictor
#* @apiVersion 1.0.0

#* Check that the API is up
#* @get /api/health
#* @serializer unboxedJSON
function() list(status = "ok", models_loaded = length(FITTED))

#* Models, scores and feature importance
#* @get /api/models
function(res) {
  res$setHeader("Content-Type", "application/json")
  res$body <- META_JSON
  res
}

#* Price from one model
#* @post /api/predict
#* @parser plain_body
#* @serializer unboxedJSON
function(req, res) {
  input <- read_house(req, allow_model = TRUE)
  if (!is.null(input$problems)) return(invalid(res, input$problems))
  c(predict_one(input$model, input$house), input$context)
}

#* Price from all five models
#* @post /api/compare
#* @parser plain_body
#* @serializer unboxedJSON
function(req, res) {
  input <- read_house(req, allow_model = FALSE)
  if (!is.null(input$problems)) return(invalid(res, input$problems))
  c(list(predictions = lapply(names(INFO), predict_one, house = input$house)), input$context)
}

#* Median values of the 15 nearest districts, used to pre-fill the form
#* @get /api/area
#* @serializer unboxedJSON
function(res, latitude = "", longitude = "") {
  num <- function(x) if (identical(x, "")) NULL else suppressWarnings(as.numeric(x))
  lat <- num(latitude)
  lon <- num(longitude)
  problems <- Filter(Negate(is.null), list(check_number("latitude", lat, "query"),
                                           check_number("longitude", lon, "query")))
  if (length(problems)) return(invalid(res, problems))

  km <- km_to_districts(lat, lon)
  near <- DISTRICTS[order(km)[1:15], ]
  fields <- setdiff(NUMERIC, c("latitude", "longitude"))
  list(typical = lapply(near[fields], function(v) round(median(v, na.rm = TRUE), 2)),
       actual_median_price = round(median(near[[TARGET]])),
       nearest_district_km = round(min(km), 1))
}

#* Points for the map
#* @get /api/districts
#* @serializer unboxedJSON
function() list(columns = c("longitude", "latitude", "price"), points = MAP_POINTS)

#* @get /
#* @serializer html
function() HOME_PAGE
