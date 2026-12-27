# India house price API. Start it from the project folder with:  Rscript run.R

# plumber runs this file from inside backend/, so paths start one level up.
ROOT <- if (dir.exists("models")) "." else ".."
source(file.path(ROOT, "R/features.R"))
source(file.path(ROOT, "R/models.R"))

META_JSON <- paste(readLines(file.path(ROOT, "models/metrics.json")), collapse = "\n")
META <- jsonlite::fromJSON(META_JSON, simplifyVector = FALSE)
INFO <- setNames(META$models, sapply(META$models, `[[`, "id"))
FITTED <- lapply(setNames(names(INFO), names(INFO)),
                 function(id) readRDS(file.path(ROOT, "models", paste0(id, ".rds"))))

HOME_PAGE <- paste(readLines(file.path(ROOT, "frontend/index.html"), encoding = "UTF-8", warn = FALSE), collapse = "\n")

HOUSES <- read.csv(file.path(ROOT, "data/houses.csv"))
HOUSES$rate <- HOUSES$price_lakh * 1e5 / HOUSES$square_feet

# One map dot per location: longitude, latitude, median price per sq ft.
PLACES <- aggregate(rate ~ longitude + latitude, HOUSES, median)
MAP <- list(
  outline = jsonlite::fromJSON(file.path(ROOT, "data/india_outline.json"), simplifyVector = FALSE),
  cities = CITIES,
  columns = c("longitude", "latitude", "price_per_sqft"),
  places = unname(as.matrix(transform(PLACES, longitude = round(longitude, 4),
                                      latitude = round(latitude, 4), rate = round(rate))))
)

LIMITS <- list(latitude = c(6.5, 37.1), longitude = c(68, 97.5),
               square_feet = c(200, 10000), bhk = c(1, 6))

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

# Returns list(house, model, context) or list(problems).
read_house <- function(req, allow_model) {
  body <- tryCatch(jsonlite::fromJSON(req$body, simplifyVector = FALSE),
                   error = function(e) NULL)
  if (!is.list(body) || is.null(names(body)))
    return(list(problems = list(problem("json", "Body should be a JSON object"))))

  problems <- Filter(Negate(is.null), lapply(names(LIMITS), function(f) check_number(f, body[[f]])))
  known <- c(names(LIMITS), names(CHOICES), if (allow_model) "model")
  for (f in setdiff(names(body), known))
    problems <- c(problems, list(problem(f, "Unknown field")))

  options <- c(CHOICES, if (allow_model) list(model = names(INFO)))
  for (f in names(options)) {
    v <- body[[f]]
    if (!is.null(v) && !(is.character(v) && length(v) == 1 && v %in% options[[f]]))
      problems <- c(problems, list(problem(f, paste("Input should be one of:", paste(options[[f]], collapse = ", ")))))
  }
  if (length(problems)) return(list(problems = problems))

  # Anything left out gets the most common answer in the data.
  for (f in names(CHOICES)) if (is.null(body[[f]])) body[[f]] <- CHOICES[[f]][1]
  city <- nearest_city(body$latitude, body$longitude)
  house <- as.data.frame(body[c(names(LIMITS), names(CHOICES))])
  house$city <- city
  km <- min(km_between(body$latitude, body$longitude, HOUSES$latitude, HOUSES$longitude))
  list(house = add_features(house),
       model = if (is.null(body$model)) META$best_model else body$model,
       context = list(nearest_city = city, nearest_listing_km = round(km, 1)))
}

# ---- Predictions -----------------------------------------------------------

nearest_city <- function(lat, lon)
  CITIES$name[which.min(km_between(lat, lon, CITIES$latitude, CITIES$longitude))]

predict_one <- function(id, house) {
  raw <- exp(MODELS[[id]]$predict(FITTED[[id]], house))
  # Keep every answer inside the prices seen in the data.
  lakh <- min(max(raw, META$price_min_lakh), META$price_max_lakh)
  list(model = id, model_name = INFO[[id]]$name,
       price = round(lakh * 100) * 1000,  # rupees, to the nearest thousand
       price_lakh = round(lakh, 2),
       typical_error_pct = INFO[[id]]$test_error_pct,
       limited_to_data_range = lakh != raw)
}

# ---- Routes ----------------------------------------------------------------

#* @apiTitle India House Price Predictor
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

#* What the 25 nearest listings look like
#* @get /api/area
#* @serializer unboxedJSON
function(res, latitude = "", longitude = "") {
  num <- function(x) if (identical(x, "")) NULL else suppressWarnings(as.numeric(x))
  lat <- num(latitude)
  lon <- num(longitude)
  problems <- Filter(Negate(is.null), list(check_number("latitude", lat, "query"),
                                           check_number("longitude", lon, "query")))
  if (length(problems)) return(invalid(res, problems))

  km <- km_between(lat, lon, HOUSES$latitude, HOUSES$longitude)
  near <- HOUSES[order(km)[1:25], ]
  list(nearest_city = nearest_city(lat, lon),
       median_price_per_sqft = round(median(near$rate)),
       median_square_feet = median(near$square_feet),
       nearest_listing_km = round(min(km), 1))
}

#* India outline, cities and listing locations for the map
#* @get /api/map
#* @serializer unboxedJSON
function() MAP

#* @get /
#* @serializer html
function() HOME_PAGE
