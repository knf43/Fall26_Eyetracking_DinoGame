# Fall26_Eyetracking_DinoGame

Fall 2026 eye-tracking and Dino game study (BLiNK Lab, Rutgers). Participants did a pre-test, played the Dino game at home, and did a post-test.

This repository has the button-press accuracy from the eye-tracking task, the gaze data extracted from the eye-tracking recordings, the working memory scores, and the analyses. The recordings themselves (EDF files) are kept in `data/edf/` on the lab computer and are not uploaded.

## Pages

- `index.Rmd` is the accuracy page (`index.html`).
- `eyetracking.Rmd` is the eye-tracking page (`eyetracking.html`), with the time course of target fixations, the growth curve analysis, and working memory.

## Folders

- `data/raw/` has one `RESULTS_FILE.txt` per session, as saved by Experiment Builder. The file name starts with the session. A three-digit session (`201`) is a pre-test and the same number with a 0 added (`2010`) is that participant's post-test.
- `data/raw/working_memory/` has the n-back and flanker files. Files from the lab are `<participant>_scores_<date>.csv`, `<participant>_nback_<date>.csv` and `<participant>_flanker_<date>.csv`. Files from the online task are `<participant>_nback_flanker_online_<date>.csv`.
- `data/tidy/button_press_trials.csv` has one row per experimental trial.
- `data/tidy/gaze_samples_pre.csv.gz` and `gaze_samples_post.csv.gz` have one row per eye-tracking sample (1000 Hz), from picture onset to the end of the trial. `ms` is the time from sentence onset and `aoi` says whether the gaze was on the target picture, the distractor picture, elsewhere, or missing.
- `data/tidy/gaze_trials.csv` has one row per trial with the time of each event in ms from sentence onset (`ms_word3_suffix` for the onset of the verb suffix and `ms_word2_C1V1` for the onset of the subject noun).
- `data/tidy/gaze_sessions.csv` has one row per session with the eye recorded and the calibration validation error.
- `data/tidy/gaze_time_course.csv` has the percentage of target fixations in 50 ms bins for each participant.
- `data/tidy/gaze_growth_curve_data.csv.gz` has the empirical logit of target fixations in each bin of each trial.
- `data/tidy/working_memory_scores.csv` has one row per participant with the n-back score (working memory) and the flanker effect (inhibitory control).
- `figures/` has the figures as png files.

## Scripts

- `run_all.R` runs everything and knits both pages.
- `scripts/00_extract_gaze_from_edf.py` reads the EDF files and writes the gaze tables.
- `scripts/01_tidy_button_press.R` reads the raw results files and writes the tidy file.
- `scripts/02_button_press_descriptives.R` calculates the accuracy descriptive statistics and makes the figure.
- `scripts/03_gaze_time_course.R` bins the gaze samples and makes the time course figures.
- `scripts/04_working_memory_scores.R` reads the working memory files and writes the scores.
- `scripts/05_gaze_growth_curve.R` fits the growth curve models and makes the model figures.

## Updating

Open `Fall26_Eyetracking_DinoGame.Rproj` in RStudio, add the new files as described below, and run `source("run_all.R")`. Every number, table and figure on both pages is recalculated. Then commit and push in GitHub Desktop.

### New working memory data

- Online task. Save the file the participant emailed into `data/raw/working_memory/` without renaming it. The name has to start with the participant number, for example `204_nback_flanker_online_2026-12-08_1357.csv`.
- Lab task. Copy the participant's three csv files from the PsychoPy `data` folder into `data/raw/working_memory/`.
- When a participant has more than one file, the most recent one is used.
- A file with no hits in the two n-back blocks after training is listed on the page and its n-back score is not used.
- A file with a flanker accuracy below 60% is listed on the page and its flanker effect is not used. The cutoff is `flanker_minimum_accuracy` in `scripts/04_working_memory_scores.R`.

### New button-press data

Copy the new `RESULTS_FILE.txt` into `data/raw/` and rename it `<session>_RESULTS_FILE.txt` (for example `2150_RESULTS_FILE.txt`).

### New recordings

Copy the new `<session>.edf` into `data/edf/`. `run_all.R` runs the extraction when there are more recordings than extracted sessions. The extraction needs Python with `pip install eyelinkio pandas numpy`.

## Notes

- Participants are identified by number only.
- The post-test of participant 221 was saved by Experiment Builder with the session name 2260. Its file here is named `2210_RESULTS_FILE.txt`, pending confirmation of which of the two 30 November sessions is 221 and which is 226.
