# Fall26_Eyetracking_DinoGame

Fall 2026 eye-tracking and Dino game study (BLiNK Lab, Rutgers). Participants did a pre-test, played the Dino game at home, and did a post-test.

This repository has the button-press accuracy from the eye-tracking task, the gaze data exported from EyeLink Data Viewer, the working memory scores, and the analyses. The recordings themselves (EDF files) and the Data Viewer session are kept on the lab computer and are not uploaded.

## Pages

- `index.Rmd` is the behavioral results page (`index.html`), with accuracy and reaction time.
- `eyetracking.Rmd` is the eye-tracking page (`eyetracking.html`), with the time course of target fixations, the generalized additive mixed models, the fixations 200 ms after each moment, working memory, and inhibitory control.

## Folders

- `data/raw/` has one `RESULTS_FILE.txt` per session, as saved by Experiment Builder. The file name starts with the session. A three-digit session (`201`) is a pre-test and the same number with a 0 added (`2010`) is that participant's post-test.
- `data/raw/working_memory/` has the n-back and flanker files. Files from the lab are `<participant>_scores_<date>.csv`, `<participant>_nback_<date>.csv` and `<participant>_flanker_<date>.csv`. Files from the online task are `<participant>_nback_flanker_online_<date>.csv`.
- `data/tidy/button_press_trials.csv` has one row per experimental trial.
- `data/dataviewer/` has the four reports exported from EyeLink Data Viewer, two Time Course (Binning) reports and two Interest Area reports, one of each for suffix onset and for subject noun onset, and a Trial Report with the time from sentence onset to the key press.
- `data/tidy/gaze_bins.csv.gz` has one row per 50 ms bin of each experimental trial, with the number of samples on the target, on the distractor, elsewhere on the screen, off the screen, and in blinks. `time` is the start of the bin in ms from the moment.
- `data/tidy/gaze_time_course.csv` has the percentage of target fixations in 50 ms bins for each participant.
- `data/tidy/gaze_gamm_data.csv.gz` has one row per 50 ms bin of each trial in the analysis window, coded as a look to the target or to the distractor.
- `data/tidy/gaze_interest_area.csv` has one row per experimental trial and moment with the word on the screen (*presente* or *pasado*) fixated from 200 to 210 ms after the moment.
- `data/raw/game_playtime.csv` has the minutes each participant played the game on each day, copied from the game tracker by participant number. It has the participants who completed the post-test. To add a participant, add one row per day with `participant`, `date` and `minutes`.
- `data/tidy/working_memory_scores.csv` has one row per participant with the n-back score (working memory) and the flanker effect (inhibitory control).
- `figures/` has the figures as png files.

## Scripts

- `run_all.R` runs everything and knits both pages.
- `scripts/01_tidy_button_press.R` reads the raw results files and writes the tidy file.
- `scripts/02_button_press_descriptives.R` calculates the accuracy descriptive statistics and makes the figure.
- `scripts/03_gaze_time_course.R` reads the Data Viewer time course reports and makes the time course figures.
- `scripts/04_working_memory_scores.R` reads the working memory files and writes the scores.
- `scripts/05_gaze_gamm.R` fits the generalized additive mixed models (mgcv) and makes the model figures.
- `scripts/06_gaze_interest_area.R` reads the Data Viewer interest area reports and fits the models of the fixations 200 ms after each moment.
- `scripts/model_fit.R` has the function that calculates marginal and conditional R² for the models.
- `scripts/07_reaction_time.R` reads the Data Viewer trial report and analyzes the reaction times of the correct responses.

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

The gaze data come from EyeLink Data Viewer. The viewing session is `F26_eyetracking_dataviewer` in the Downloads folder. Keep it out of Desktop and Documents, which sync to iCloud. Quit Grammarly before making reports, because Data Viewer cannot save reports while Grammarly is running.

1. Open `F26_eyetracking_dataviewer.evs` in Data Viewer.
2. Choose File, Import Data, Multiple EyeLink Data Files, pick the `results` folder of the experiment, click Select None, check only the new sessions, and click Import. Each EDF file has to stay in its session folder next to its `aoi` folder.
3. Click the session name at the top of the list on the left so that all sessions are included.
4. Make the five reports from Analysis, Reports. Before each one, choose its interest period in the menu on the toolbar. The variables and settings are saved in the session. Save each report with the same name as before so that it replaces the old one.

| Report | Interest period | File name |
|---|---|---|
| Time Course (Binning) Analysis | `suffix_500before_750after` | `time_course_suffix_onset.txt` |
| Time Course (Binning) Analysis | `noun_500before_750after` | `time_course_subject_noun_onset.txt` |
| Interest Area Report | `suffix_200to210` | `interest_area_suffix_onset_200to210.txt` |
| Interest Area Report | `noun_200to210` | `interest_area_subject_noun_onset_200to210.txt` |
| Trial Report | `sentence_onset_to_response` | `trial_report_sentence_onset_to_response.txt` |

5. Copy the five files from the session's `Output` folder into `data/dataviewer/`.

Data Viewer settings used for these reports

- Interest periods start at the message `word3_suffix` (suffix onset) or `word2_C1V1` (subject noun onset). The time course periods start 500 ms before the message and last 1,250 ms. The interest area periods start 200 ms after the message and last 10 ms. The reaction time period starts at the message `SENTENCE_ONSET` and ends at the message `KEYBOARD_RESPONSE`, and its duration (`IP_DURATION`) is the reaction time.
- Preferences, Data Filters, Show Interest Areas Pre Interest Period is checked. The interest areas are loaded at the start of each trial, before the interest period, and Data Viewer leaves them out of the reports when this box is not checked.
- Time course reports have 50 ms bins, interest areas 1 and 2 (target and distractor), proportions across all on-screen samples, and all samples in fixations and saccades.

## Notes

- Participants are identified by number only.
- The `RT` column of the `RESULTS_FILE.txt` files is not used. The experiment subtracts the sentence onset time from the key-press time only on incorrect trials, so on correct trials `RT` is a clock time. The reaction times come from the recordings instead.
- The gaze tables from the earlier direct reading of the EDF files (`scripts/00_extract_gaze_from_edf.py`, `data/tidy/gaze_samples_pre.csv.gz`, `gaze_samples_post.csv.gz`, `gaze_trials.csv` and `gaze_sessions.csv`) are no longer used by any page. For participant 205 they gave the same sample counts as the Data Viewer time course report in every bin.
- The post-test of participant 221 was saved by Experiment Builder with the session name 2260. Its files here are named `2210_RESULTS_FILE.txt` and, in Data Viewer, session `2210` (imported from a copy of the recording named `2210.edf`), pending confirmation of which of the two 30 November sessions is 221 and which is 226.
