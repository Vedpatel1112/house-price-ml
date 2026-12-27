# Installs any missing packages, then starts the app.
# In a terminal:  Rscript run.R      In RStudio: open this file and click Source.

if (!file.exists("backend/plumber.R"))
  stop("Run this from the project folder (RStudio: Session > Set Working Directory > To Source File Location).")

needed <- c("plumber", "jsonlite", "rpart", "ranger", "gbm", "glmnet")
missing <- needed[!sapply(needed, requireNamespace, quietly = TRUE)]
if (length(missing)) {
  message("Installing: ", paste(missing, collapse = ", "))
  lib <- Sys.getenv("R_LIBS_USER")
  dir.create(lib, recursive = TRUE, showWarnings = FALSE)
  .libPaths(c(lib, .libPaths()))
  # On Windows, use ready-made packages so Rtools is not needed.
  if (.Platform$OS.type == "windows") options(pkgType = "binary")
  install.packages(missing, lib = lib, repos = "https://cloud.r-project.org")
}

url <- "http://127.0.0.1:8000"
api <- plumber::pr("backend/plumber.R", envir = new.env(parent = globalenv()))
api <- plumber::pr_set_docs(api, TRUE)
message("House Price Predictor: ", url, "  (press Ctrl+C or Stop to quit)")
if (.Platform$OS.type == "windows" || interactive()) later::later(function() browseURL(url), 1)
plumber::pr_run(api, host = "127.0.0.1", port = 8000, quiet = TRUE)
