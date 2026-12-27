# Shared by training and the API, so both build features the same way.

NUMERIC <- c("latitude", "longitude", "median_income", "housing_median_age",
             "rooms_per_household", "bedrooms_per_household", "people_per_household")
FEATURES <- c(NUMERIC, "ocean_proximity")
TARGET <- "median_house_value"
OCEAN <- c("<1H OCEAN", "INLAND", "ISLAND", "NEAR BAY", "NEAR OCEAN")

# Read the CSV and turn district totals into per-household averages.
load_districts <- function(path = "data/housing.csv") {
  df <- read.csv(path)
  df$rooms_per_household <- df$total_rooms / df$households
  df$bedrooms_per_household <- df$total_bedrooms / df$households
  df$people_per_household <- df$population / df$households
  df$ocean_proximity <- factor(df$ocean_proximity, levels = OCEAN)
  df[, c(FEATURES, TARGET)]
}

# glmnet needs a numeric matrix, so text categories become 0/1 columns.
to_matrix <- function(df) model.matrix(reformulate(FEATURES), df)[, -1]
