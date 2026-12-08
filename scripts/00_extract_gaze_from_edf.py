"""Extract gaze samples, events and trial information from the EyeLink EDF files.

Reads data/edf/<session>.edf and writes to data/tidy/:
  gaze_samples_pre.csv.gz, gaze_samples_post.csv.gz  one row per sample (1000 Hz)
  gaze_trials.csv                                     one row per trial, with event times
  gaze_sessions.csv                                   one row per session, with calibration

Times are in ms from sentence onset. Samples run from picture onset to the end of the trial.
Requires: pip install eyelinkio pandas numpy
"""
import glob
import os
import re

import eyelinkio
import numpy as np
import pandas as pd

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
edf_folder = os.path.join(root, "data", "edf")
tidy_folder = os.path.join(root, "data", "tidy")

# messages sent by experiment builder with a time offset
events = ["word1", "word2_C1V1", "word3_C1V1", "word3_20msAfterV1", "word3_C2", "word3_C3",
          "word3_suffix", "word4_C1V1", "word5", "end_sentence"]
# messages sent at the moment of the event
screens = ["DISPLAY_FIXATION", "DISPLAY_IMAGES", "SENTENCE_ONSET", "KEYBOARD_RESPONSE", "DISPLAY_BLANK"]
variables = ["Trial_Index_", "version", "cond", "verb", "sentence", "practiceornot", "id",
             "targetside", "KEY_PRESSED", "ACCURACY", "correctresponse"]


def read_session(path):
    session = os.path.basename(path)[:-4]
    edf = eyelinkio.read_edf(path)
    times, x, y = edf["times"], edf["samples"][0], edf["samples"][1]
    messages = edf["discrete"]["messages"]
    message_times = messages["stime"].astype(float)
    texts = [m.decode(errors="replace") if isinstance(m, bytes) else str(m) for m in messages["msg"]]

    validation = [t for t in texts if t.startswith("!CAL VALIDATION") and "ERROR" in t]
    found = re.search(r"(GOOD|FAIR|POOR) ERROR ([\d.]+) avg\. ([\d.]+) max", validation[-1]) if validation else None
    session_row = dict(session=session, date=str(edf["info"]["meas_date"]), eye=edf["info"]["eye"],
                       sfreq=edf["info"]["sfreq"],
                       validation_quality=found.group(1) if found else "",
                       validation_error_avg_deg=float(found.group(2)) if found else np.nan,
                       validation_error_max_deg=float(found.group(3)) if found else np.nan)

    trial_starts = [i for i, t in enumerate(texts) if t.startswith("TRIALID")]
    trial_rows, sample_tables = [], []
    for k, first in enumerate(trial_starts):
        last = trial_starts[k + 1] if k + 1 < len(trial_starts) else len(texts)
        row, seconds = dict(session=session), {}
        for i in range(first, last):
            parts = texts[i].split(None, 1)
            offset, name = 0.0, texts[i]
            if len(parts) == 2 and re.fullmatch(r"-?\d+", parts[0]):
                offset, name = float(parts[0]), parts[1]
            name = name.strip()
            if name in events or name in screens:
                # the event happened at the message time minus the offset
                seconds.setdefault(name, message_times[i] - offset / 1000)
            if name.startswith("!V TRIAL_VAR "):
                key_value = name[len("!V TRIAL_VAR "):].split(None, 1)
                if key_value[0] in variables:
                    row[key_value[0]] = key_value[1] if len(key_value) > 1 else ""
        if "SENTENCE_ONSET" not in seconds:
            continue
        onset = seconds["SENTENCE_ONSET"]
        start, end = np.searchsorted(times, [seconds.get("DISPLAY_IMAGES", onset), seconds.get("DISPLAY_BLANK", onset + 5)])
        xs, ys = x[start:end], y[start:end]
        # interest areas from the .ias files: left and right half of the screen, y from 270 to 810
        left = (xs >= 0) & (xs < 960) & (ys >= 270) & (ys <= 810)
        right = (xs >= 960) & (xs <= 1920) & (ys >= 270) & (ys <= 810)
        target_is_left = str(row.get("targetside", "")).lower() == "left"
        target, distractor = (left, right) if target_is_left else (right, left)
        aoi = np.where(np.isnan(xs), "missing", np.where(target, "target", np.where(distractor, "distractor", "other")))
        for name, value in seconds.items():
            if name != "SENTENCE_ONSET":
                row["ms_" + name] = round(1000 * (value - onset))
        row["n_samples"] = len(xs)
        row["pct_missing"] = round(100 * float(np.mean(np.isnan(xs))), 1) if len(xs) else np.nan
        trial_rows.append(row)
        sample_tables.append(pd.DataFrame(dict(
            session=session, trial=int(row["Trial_Index_"]),
            ms=np.round(1000 * (times[start:end] - onset)).astype(int),
            x=pd.array(np.round(xs), dtype="Int64"), y=pd.array(np.round(ys), dtype="Int64"), aoi=aoi)))
    return session_row, pd.DataFrame(trial_rows), pd.concat(sample_tables)


def add_participant(table):
    table.insert(0, "participant", table["session"].str[:3])
    table.insert(1, "test", np.where(table["session"].str.len() == 3, "pre", "post"))
    return table


results = [read_session(path) for path in sorted(glob.glob(os.path.join(edf_folder, "*.edf")))]
sessions = add_participant(pd.DataFrame([r[0] for r in results]))
trials = add_participant(pd.concat([r[1] for r in results], ignore_index=True))
samples = add_participant(pd.concat([r[2] for r in results], ignore_index=True)).drop(columns="session")

trials = trials.rename(columns={"Trial_Index_": "trial", "practiceornot": "trial_type", "id": "item",
                                "ACCURACY": "accuracy", "targetside": "target_side",
                                "KEY_PRESSED": "key_pressed", "correctresponse": "correct_key"})
trials["trial"] = trials["trial"].astype(int)
trials["stress"] = np.where(trials["cond"].astype(str) == "1", "paroxytone", "oxytone")
first = ["participant", "test", "trial", "trial_type", "item", "verb", "sentence", "stress", "version",
         "target_side", "key_pressed", "correct_key", "accuracy", "n_samples", "pct_missing"]
trials = trials[first + [c for c in trials.columns if c.startswith("ms_")]].sort_values(["participant", "test", "trial"])

for test in ["pre", "post"]:
    samples[samples["test"] == test].to_csv(os.path.join(tidy_folder, f"gaze_samples_{test}.csv.gz"), index=False)
trials.to_csv(os.path.join(tidy_folder, "gaze_trials.csv"), index=False)
sessions.to_csv(os.path.join(tidy_folder, "gaze_sessions.csv"), index=False)
print(len(sessions), "sessions,", len(trials), "trials,", len(samples), "samples")
