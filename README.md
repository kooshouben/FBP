# FBP Audience-Energy Reactive Prototype

This repository contains a prototype for studying how audience-energy-reactive visuals and lighting may influence the shared experience of a live music performance. The prototype compares two visual conditions using the same stage design, music, room, and screen setup.

## Experimental Conditions

- **Condition A — Audio Reactive:** Visuals and lighting respond to audio features such as spectral analysis, bass, and beat information. This represents a conventional audio-visual show in which the performance follows the music.
- **Condition B — Audience-Energy Reactive:** An overhead camera captures group movement. TouchDesigner extracts normalized movement values from the image, and a Processing application uses a Weka4P K-nearest-neighbors (KNN) model to estimate crowd energy. The prediction is sent back to TouchDesigner to influence the visuals and lighting.

The intended energy categories are low/ambient, building/swaying, and high/peak. The current Processing sketch displays four prediction labels (`DEAD`, `LOW`, `MID`, `HIGH`); confirm the training data and model labels match the categories used in the study.

The camera pipeline is intended for macroscopic group movement analysis, not face recognition or identity tracking. The Processing sketch also supports optional operator-entered group and participant behavior annotations; collect and handle these only as described in the study consent materials.

## Repository Contents

| File | Purpose |
| --- | --- |
| `FBP_TD1_A.toe` | TouchDesigner project for the audio-reactive condition. |
| `FBP_TD1_A_VR_Interactive.toe` | TouchDesigner audio-reactive project with interactive/VR support. |
| `FBP_TD1_B.toe` | TouchDesigner project for the audience-energy-reactive condition. |
| `CrowdEnergy_weka4p_v3.pde` | Processing application for OSC communication, KNN predictions, and study logging. |

The SketchUp stage model and the classifier training/model files are not currently included in this repository. Add the stage model and any required training assets separately if you intend to run the full prototype.

## Study Setup

The planned user test takes place in a closed university room. A screen displays the visual and lighting response on the stage model. Keep the environment consistent across conditions: use the same room, stage design, screen, music track, and playback level.

The planned study uses four groups of 3–5 participants, with two tests per condition. Each participant session is expected to take approximately 15 minutes, including consent, the interaction, and a post-test survey. The music interaction is expected to last approximately five minutes. The music track is approximately 3–4 minutes and contains energy cycles for comparison during analysis.

## Requirements

- TouchDesigner 2025
- Processing 4.5.8
- SketchUp 2027, if using or editing the stage model
- DroidCam app on the phone and DroidCam client on the computer for the overhead camera
- Processing libraries: `oscP5`, `netP5`, and `Weka4P`
- An overhead camera view connected to the TouchDesigner motion-analysis network

### Overhead Camera with DroidCam

1. Install the DroidCam app on the phone and the DroidCam client on the computer.
2. Mount the phone securely above the participant area, aimed down at the group.
3. Connect the phone and computer using a connection method supported by your DroidCam setup.
4. Start the DroidCam stream and select it as the camera/video source in TouchDesigner.
5. Frame the area so the full participant space and the intended analysis zones are visible.
6. Keep the camera position, framing, and lighting consistent between Condition A and Condition B.

DroidCam provides the video stream; TouchDesigner performs the image/motion analysis. Do not record or retain identifiable footage unless it is explicitly covered by the study consent and data-handling plan.

## Processing Setup

1. Open `CrowdEnergy_weka4p_v3.pde` in Processing 4.5.8.
2. Install the `oscP5`, `netP5`, and `Weka4P` libraries.
3. Create a `data` folder in the Processing sketch folder.
4. Add either `crowd_knn5.model` or `crowd_training3.arff` to that folder.
5. Run the sketch.

The sketch loads `crowd_knn5.model` if it is present. Otherwise, it loads `crowd_training3.arff`, trains a KNN model with `k=5`, and saves a model file. These model/training files are not included here. Without a trained model, predictions should not be treated as valid study results.

## OSC Communication

Processing listens for OSC messages on UDP port `6448`. TouchDesigner should send:

- `/total`
- `/zone1` or `/zone_1`
- `/zone2` or `/zone_2`
- `/zone3` or `/zone_3`
- `/zone4` or `/zone_4`
- `/song_time`
- `/song_energy`
- `/play_state`

The zone values represent normalized movement features for four image regions; `total` is the overall movement feature. Song time, song energy, and play state are used to synchronize the log with the music.

Processing sends `/crowd_ai` to `127.0.0.1:7000` with the predicted class index and the continuous total movement value. Ensure TouchDesigner is listening on that address and port.

## Running a Condition

1. Open the corresponding TouchDesigner project:
   - `FBP_TD1_A.toe` for Condition A
   - `FBP_TD1_B.toe` for Condition B
   - `FBP_TD1_A_VR_Interactive.toe` for the interactive/VR variant
2. Start the DroidCam stream and verify its video is available in TouchDesigner.
3. Start the Processing sketch and verify the OSC values are updating.
4. Press `R` in Processing to toggle live `/crowd_ai` output:
   - Off for Condition A
   - On for Condition B
5. Start the same music track and follow the study procedure for the condition being tested.

## Processing Controls and Logging

| Key | Action |
| --- | --- |
| `R` | Toggle live `/crowd_ai` output. |
| `T` | Retrain and save the KNN model from `crowd_training3.arff`. |
| `SPACE` | Manually start or stop CSV recording. |
| `1` | Tag group observation as Peak/Hype. |
| `2` | Tag group observation as Dip/Drop. |
| `3` | Tag group observation as Singing/Hands. |
| `4` | Tag group observation as Talking/Distracted. |
| `0` | Clear the group observation. |
| `Q`, `W`, `E`, `A` | Select participant P1, P2, P3, or P4 for an optional behavior annotation. |
| `Z`, `X`, `C` | Annotate the selected participant as accidental motion, not dancing, or leading hype. |

Recording automatically starts when `/play_state` changes from stopped to playing and saves when it changes back to stopped. It records approximately 10 rows per second in the Processing sketch's `data` folder. Filenames use the `CondA_study_log_...csv` or `CondB_study_log_...csv` pattern depending on whether live prediction output is enabled when recording starts.

The CSV includes timestamps, playback state, song time and energy, movement features, predicted class and label, and optional behavior annotations. Keep consent forms and study data handled according to the approved research and data-protection process; do not commit participant data or identifiable camera footage to this repository.
