import Weka4P.*;
import oscP5.*;
import netP5.*;

OscP5 oscP5;
NetAddress tdDestination;
Weka4P wp;

// 5 motion features arriving from TouchDesigner: [total, zone_1, zone_2, zone_3, zone_4]
float[] features = new float[5];
String[] featureNames = {"total", "zone_1", "zone_2", "zone_3", "zone_4"};
String[] classNames = {"0: DEAD", "1: LOW", "2: MID", "3: HIGH"};

// 3 synced song & transport channels arriving from TouchDesigner
float songTime = 0.0;
float songEnergy = 0.0;
int playState = 0;
int prevPlayState = 0;

int predictedClass = 0;
boolean livePredictMode = true; // Toggleable with [R] (OFF during Condition A, ON during Condition B)
String modelStatus = "Not loaded";

// Study logger state (10 Hz CSV)
Table logTable;
boolean isRecording = false;
String currentGroupObs = "none";
String pendingIndividualEvent = "none";
String lastIndividualDisplay = "none";
String selectedParticipant = "";
long participantSelectMillis = 0;

String currentFileName = "";
long recordStartMillis = 0;
long lastLogMillis = 0;
int logIntervalMs = 100; // 10 Hz

void setup() {
  size(620, 530);
  oscP5 = new OscP5(this, 6448);
  tdDestination = new NetAddress("127.0.0.1", 7000);
  wp = new Weka4P(this);

  initLogTable();

  // Auto-load saved KNN model if present; otherwise train from crowd_training3.arff
  if (dataFile("crowd_knn5.model").exists()) {
    wp.loadModel("crowd_knn5.model");
    modelStatus = "Loaded data/crowd_knn5.model";
    println(modelStatus);
  } else if (dataFile("crowd_training3.arff").exists()) {
    wp.loadTrainARFF("crowd_training3.arff");
    wp.trainKNN(5);
    wp.saveModel("crowd_knn5.model");
    modelStatus = "Trained from crowd_training3.arff (KNN k=5)";
    println(modelStatus);
  } else {
    modelStatus = "WARNING: No model or crowd_training3.arff found in /data";
    println(modelStatus);
  }
}

void draw() {
  background(24);
  fill(255);
  textSize(15);
  text("CROWD ENERGY PIPELINE + SYNCED STUDY LOGGER", 20, 30);

  // Display live incoming TouchDesigner motion values
  textSize(13);
  for (int i = 0; i < 5; i++) {
    fill(180);
    text(featureNames[i] + ": " + nf(features[i], 1, 3), 20, 68 + i * 24);
    fill(0, 200, 150);
    rect(155, 56 + i * 24, constrain(features[i], 0, 1) * 420, 14);
  }

  // Display synced song_energy bar + song_time & play_state
  fill(180);
  text("song_energy: " + nf(songEnergy, 1, 3), 20, 194);
  fill(255, 165, 60);
  rect(155, 182, constrain(songEnergy, 0, 1) * 420, 14);

  fill(200);
  text("song_time: " + nf(songTime, 1, 2) + " s   |   play_state: " + playState + (playState == 1 ? " (PLAYING)" : " (IDLE)"), 20, 224);

  // Always compute predicted class for logging; send OSC to TD only when livePredictMode is ON
  int rawPred = (int) wp.getPredictionIndex(features);
  predictedClass = constrain(rawPred, 0, classNames.length - 1);

  if (livePredictMode) {
    sendPredictionToTD(predictedClass, features[0]);
    fill(80, 220, 255);
    text("LIVE OSC OUT [R]: ON (Cond B)  |  Predicted = " + classNames[predictedClass], 20, 254);
  } else {
    fill(160);
    text("LIVE OSC OUT [R]: OFF (Cond A) |  Predicted = " + classNames[predictedClass], 20, 254);
  }

  fill(140);
  textSize(12);
  text("Model: " + modelStatus + "  ([T] to retrain)", 20, 276);

  // Study logger status & 10 Hz row capture
  if (isRecording) {
    if (millis() - lastLogMillis >= logIntervalMs) {
      logStudyRow();
      lastLogMillis = millis();
    }
    fill(255, 80, 80);
    textSize(13);
    text("RECORDING: " + currentFileName + " (" + logTable.getRowCount() + " rows)", 20, 312);
  } else {
    fill(170);
    textSize(13);
    text("Logger: STOPPED (Auto-triggers on /play_state)  |  Rows: " + logTable.getRowCount(), 20, 312);
  }

  // Clear participant selection if no behavior key is pressed within 3 seconds
  if (selectedParticipant.length() > 0 && millis() - participantSelectMillis > 3000) {
    selectedParticipant = "";
  }

  fill(255, 220, 100);
  text("Group State Tag: " + currentGroupObs, 20, 338);

  fill(180, 230, 255);
  String indivPrompt = selectedParticipant.length() > 0
    ? "Selecting " + selectedParticipant + " -> press [Z] Accidental, [X] Not Dancing, [C] Leading Hype"
    : "Last Individual Stamp: " + lastIndividualDisplay;
  text(indivPrompt, 20, 360);

  // Controls reference
  fill(155);
  textSize(12);
  text("System:   [SPACE] Manual Start/Stop CSV   |   [R] Toggle /crowd_ai Out", 20, 400);
  text("Group:    [1] Peak/Hype  [2] Dip/Drop  [3] Singing/Hands  [4] Talking  [0] Clear", 20, 422);
  text("Solo (2-step): [Q] P1  [W] P2  [E] P3  [A] P4  ->  [Z] Accidental  [X] Still  [C] Hype", 20, 444);
  text("OSC In: 6448 (/total, /zone1..4, /song_time, /song_energy, /play_state) -> Out: 7000", 20, 488);
}

// Receive packets from TouchDesigner OSC Out CHOP
void oscEvent(OscMessage msg) {
  if (msg.typetag().length() == 0) return;

  float val = 0.0;
  char tag = msg.typetag().charAt(0);
  if (tag == 'f') {
    val = msg.get(0).floatValue();
  } else if (tag == 'i') {
    val = msg.get(0).intValue();
  } else {
    return;
  }

  String addr = msg.addrPattern();

  if (addr.equals("/total") || addr.endsWith("/total")) {
    features[0] = val;
  } else if (addr.equals("/zone_1") || addr.equals("/zone1") || addr.endsWith("/zone_1") || addr.endsWith("/zone1")) {
    features[1] = val;
  } else if (addr.equals("/zone_2") || addr.equals("/zone2") || addr.endsWith("/zone_2") || addr.endsWith("/zone2")) {
    features[2] = val;
  } else if (addr.equals("/zone_3") || addr.equals("/zone3") || addr.endsWith("/zone_3") || addr.endsWith("/zone3")) {
    features[3] = val;
  } else if (addr.equals("/zone_4") || addr.equals("/zone4") || addr.endsWith("/zone_4") || addr.endsWith("/zone4")) {
    features[4] = val;
  } else if (addr.equals("/song_time") || addr.endsWith("/song_time")) {
    songTime = val;
  } else if (addr.equals("/song_energy") || addr.endsWith("/song_energy")) {
    songEnergy = val;
  } else if (addr.equals("/play_state") || addr.endsWith("/play_state")) {
    int newPlayState = (val >= 0.5) ? 1 : 0;

    // Auto-start CSV on rising edge (0 -> 1)
    if (prevPlayState == 0 && newPlayState == 1 && !isRecording) {
      startRecording();
    }
    // Auto-save CSV on falling edge (1 -> 0)
    else if (prevPlayState == 1 && newPlayState == 0 && isRecording) {
      stopAndSaveRecording();
    }

    prevPlayState = newPlayState;
    playState = newPlayState;
  }
}

// Send predicted discrete state + continuous total energy back to TouchDesigner
void sendPredictionToTD(int state, float totalEnergy) {
  OscMessage out = new OscMessage("/crowd_ai");
  out.add(state);       // Discrete class (0, 1, 2, 3)
  out.add(totalEnergy); // Continuous float (0.0 - 1.0)
  oscP5.send(out, tdDestination);
}

void initLogTable() {
  logTable = new Table();
  logTable.addColumn("timestamp_ms");
  logTable.addColumn("elapsed_s");
  logTable.addColumn("clock_time");
  logTable.addColumn("play_state");
  logTable.addColumn("song_time");
  logTable.addColumn("song_energy");
  logTable.addColumn("live_osc_out");
  for (String name : featureNames) {
    logTable.addColumn(name);
  }
  logTable.addColumn("predicted_class");
  logTable.addColumn("predicted_label");
  logTable.addColumn("group_observation");
  logTable.addColumn("individual_event");
}

void startRecording() {
  initLogTable();
  String modePrefix = livePredictMode ? "CondB_" : "CondA_";
  currentFileName = modePrefix + "study_log_" + year() + nf(month(), 2) + nf(day(), 2) + "_" + nf(hour(), 2) + nf(minute(), 2) + nf(second(), 2) + ".csv";
  recordStartMillis = millis();
  lastLogMillis = millis();
  isRecording = true;
  logStudyRow(); // Capture t = 0.00s immediately
  println("Started recording: data/" + currentFileName);
}

void stopAndSaveRecording() {
  isRecording = false;
  saveTable(logTable, "data/" + currentFileName);
  println("Saved " + logTable.getRowCount() + " rows to data/" + currentFileName);
}

void logStudyRow() {
  TableRow row = logTable.addRow();
  row.setLong("timestamp_ms", millis());
  row.setFloat("elapsed_s", (millis() - recordStartMillis) / 1000.0);
  row.setString("clock_time", nf(hour(), 2) + ":" + nf(minute(), 2) + ":" + nf(second(), 2));
  row.setInt("play_state", playState);
  row.setFloat("song_time", songTime);
  row.setFloat("song_energy", songEnergy);
  row.setInt("live_osc_out", livePredictMode ? 1 : 0);
  for (int i = 0; i < 5; i++) {
    row.setFloat(featureNames[i], features[i]);
  }
  row.setInt("predicted_class", predictedClass);
  row.setString("predicted_label", classNames[predictedClass]);
  row.setString("group_observation", currentGroupObs);
  row.setString("individual_event", pendingIndividualEvent);

  // Reset one-shot individual event after writing it to the CSV row
  pendingIndividualEvent = "none";
}

void stampIndividual(String behavior) {
  if (selectedParticipant.length() > 0) {
    pendingIndividualEvent = selectedParticipant + ":" + behavior;
    lastIndividualDisplay = pendingIndividualEvent + " @ " + nf(songTime, 1, 1) + "s";
    selectedParticipant = "";
  }
}

void keyPressed() {
  if (key == ' ') {
    if (!isRecording) {
      startRecording();
    } else {
      stopAndSaveRecording();
    }
  } else if (key == 'r' || key == 'R') {
    livePredictMode = !livePredictMode;
  } else if (key == 't' || key == 'T') {
    if (dataFile("crowd_training3.arff").exists()) {
      wp.loadTrainARFF("crowd_training3.arff");
      wp.trainKNN(5);
      wp.saveModel("crowd_knn5.model");
      modelStatus = "Retrained from crowd_training3.arff";
      println(modelStatus);
    }
  }
  // Ongoing group observations
  else if (key == '1') currentGroupObs = "Peak/Hype";
  else if (key == '2') currentGroupObs = "Dip/Drop";
  else if (key == '3') currentGroupObs = "Singing/Hands";
  else if (key == '4') currentGroupObs = "Talking/Distracted";
  else if (key == '0') currentGroupObs = "none";

  // Two-step individual anomaly stamps (P1-P4 -> behavior)
  else if (key == 'q' || key == 'Q') { selectedParticipant = "P1"; participantSelectMillis = millis(); }
  else if (key == 'w' || key == 'W') { selectedParticipant = "P2"; participantSelectMillis = millis(); }
  else if (key == 'e' || key == 'E') { selectedParticipant = "P3"; participantSelectMillis = millis(); }
  else if (key == 'a' || key == 'A') { selectedParticipant = "P4"; participantSelectMillis = millis(); }
  else if (key == 'z' || key == 'Z') stampIndividual("Accidental_Motion");
  else if (key == 'x' || key == 'X') stampIndividual("Not_Dancing");
  else if (key == 'c' || key == 'C') stampIndividual("Leading_Hype");
}
