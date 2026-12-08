# Fall26_Eyetracking_DinoGame

Fall 2026 eye-tracking and Dino game study (BLiNK Lab, Rutgers). Participants did a pre-test, played the Dino game at home, and did a post-test.

This repository currently has the button-press accuracy from the eye-tracking task. The eye-tracking recordings are not here yet.

## Folders

- `data/raw/` has one `RESULTS_FILE.txt` per session, as saved by Experiment Builder. The file name starts with the session. A three-digit session (`201`) is a pre-test and the same number with a 0 added (`2010`) is that participant's post-test.
- `data/tidy/button_press_trials.csv` has one row per experimental trial.
- `scripts/01_tidy_button_press.R` reads the raw files and writes the tidy file.
- `scripts/02_button_press_descriptives.R` calculates the descriptive statistics and makes the figures.
- `figures/` has the figures as png files.
- `index.Rmd` is the results page and `index.html` is the knitted page.

## Updating with new sessions

1. Copy the new `RESULTS_FILE.txt` into `data/raw/` and rename it `<session>_RESULTS_FILE.txt` (for example `2150_RESULTS_FILE.txt`).
2. Open `Fall26_Eyetracking_DinoGame.Rproj` in RStudio.
3. Run `rmarkdown::render("index.Rmd")`. Every number, table and figure on the page is recalculated.

## Notes

- Participants are identified by number only.
- The post-test of participant 221 was saved by Experiment Builder with the session name 2260. Its file here is named `2210_RESULTS_FILE.txt`, pending confirmation of which of the two 30 November sessions is 221 and which is 226.
