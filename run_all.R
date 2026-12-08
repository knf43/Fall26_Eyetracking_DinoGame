# libraries
library(here)

# gaze extraction when there are new recordings in data/edf
recordings <- list.files(here("data", "edf"), pattern = "\\.edf$")
extracted_sessions <- read.csv(here("data", "tidy", "gaze_sessions.csv"))
if (length(recordings) > nrow(extracted_sessions)) {
  status <- system2("python3", shQuote(here("scripts", "00_extract_gaze_from_edf.py")))
  if (status != 0) stop("The gaze extraction did not run. See the README section on new recordings.")
}

# pages
rmarkdown::render(here("index.Rmd"))
rmarkdown::render(here("eyetracking.Rmd"))
