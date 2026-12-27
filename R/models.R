# The five models. Each has a name, a fit function and a predict function.
# All of them learn log(price): a 10% error then counts the same on a 30 lakh
# flat as on a 3 crore one, instead of the costliest homes deciding everything.
suppressPackageStartupMessages({
  library(rpart)
  library(ranger)
  library(gbm)
  library(glmnet)
})

TARGET <- "log_price"
FORMULA <- reformulate(FEATURES, TARGET)
GBM_TREES <- 2000

MODELS <- list(
  linear_regression = list(
    name = "Linear Regression",
    fit = function(d) {
      m <- lm(FORMULA, d, model = FALSE, y = FALSE)
      # Drop per-row data that prediction does not need.
      m$residuals <- m$fitted.values <- m$effects <- NULL
      m$qr$qr <- m$qr$qr[seq_len(m$rank), , drop = FALSE]
      attr(m$terms, ".Environment") <- globalenv()
      m
    },
    predict = function(m, d) unname(predict(m, d))
  ),
  ridge = list(
    name = "Ridge Regression",
    fit = function(d) {
      x <- to_matrix(d)
      # glmnet needs a falling path of penalties; prediction uses the last one.
      m <- glmnet(x, d[[TARGET]], alpha = 0, lambda = c(1, 0.1, 0.01))
      m$call <- NULL
      m
    },
    predict = function(m, d) as.vector(predict(m, to_matrix(d), s = 0.01))
  ),
  decision_tree = list(
    name = "Decision Tree",
    fit = function(d) {
      m <- rpart(FORMULA, d, method = "anova", y = FALSE,
                 control = rpart.control(cp = 0.0001, maxdepth = 15, minbucket = 10, xval = 0))
      m$where <- NULL
      attr(m$terms, ".Environment") <- globalenv()
      m
    },
    predict = function(m, d) unname(predict(m, d))
  ),
  random_forest = list(
    name = "Random Forest",
    fit = function(d) {
      m <- ranger(FORMULA, d, num.trees = 150, mtry = 5, min.node.size = 5,
                  respect.unordered.factors = "order", seed = 42)
      m$predictions <- NULL
      m
    },
    predict = function(m, d) predict(m, d, num.threads = 1)$predictions
  ),
  gradient_boosting = list(
    name = "Gradient Boosting",
    fit = function(d) {
      m <- gbm(FORMULA, "gaussian", d, n.trees = GBM_TREES, interaction.depth = 8,
               shrinkage = 0.05, n.minobsinnode = 10, bag.fraction = 0.7, keep.data = FALSE)
      m$fit <- NULL
      m
    },
    predict = function(m, d) predict(m, d, n.trees = GBM_TREES)
  )
)
