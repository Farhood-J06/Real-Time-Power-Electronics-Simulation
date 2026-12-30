# Experiment directory

Download a Word file to edit the report. The PDFs provide fixed pagination. The evidence column links to the relevant experiment folder.

| ID | Experiment | English reports | Evidence |
| --- | --- | --- | --- |
| 00 | Van der Pol startup check | [PDF](../Experiments/Test_00_Startup/Report/Experiment_00.pdf) · [Word](../Experiments/Test_00_Startup/Report/Experiment_00.docx) | [Observation only](../Experiments/Test_00_Startup) |
| 01 | Sine wave at 100 µs | [PDF](../Experiments/Test_01_Sine_100us/Report/Experiment_01.pdf) · [Word](../Experiments/Test_01_Sine_100us/Report/Experiment_01.docx) | [MAT/CSV checked](../Experiments/Test_01_Sine_100us) |
| 02 | Sine wave at 50 µs | [PDF](../Experiments/Test_02_Sine_50us/Report/Experiment_02.pdf) · [Word](../Experiments/Test_02_Sine_50us/Report/Experiment_02.docx) | [Rate mismatch verified](../Experiments/Test_02_Sine_50us) |
| 03 | RC charging at 100 µs | [PDF](../Experiments/Test_03_RC_100us/Report/Experiment_03.pdf) · [Word](../Experiments/Test_03_RC_100us/Report/Experiment_03.docx) | [MAT/CSV checked](../Experiments/Test_03_RC_100us) |
| 03B | RC charging at 50 µs | [PDF](../Experiments/Test_03_RC_50us/Report/Experiment_03B.pdf) · [Word](../Experiments/Test_03_RC_50us/Report/Experiment_03B.docx) | [Offline checked](../Experiments/Test_03_RC_50us) |
| 04 | RL current rise at 100 µs | [PDF](../Experiments/Test_04_RL_100us/Report/Experiment_04.pdf) · [Word](../Experiments/Test_04_RL_100us/Report/Experiment_04.docx) | [MAT/CSV checked](../Experiments/Test_04_RL_100us) |
| 04B | RL current rise at 50 µs | [PDF](../Experiments/Test_04_RL_50us/Report/Experiment_04B.pdf) · [Word](../Experiments/Test_04_RL_50us/Report/Experiment_04B.docx) | [Offline checked](../Experiments/Test_04_RL_50us) |
| 05 | Series RLC transient at 100 µs | [PDF](../Experiments/Test_05_RLC_100us/Report/Experiment_05.pdf) · [Word](../Experiments/Test_05_RLC_100us/Report/Experiment_05.docx) | [MAT/CSV checked](../Experiments/Test_05_RLC_100us) |
| 05B | Series RLC transient at 50 µs | [PDF](../Experiments/Test_05_RLC_50us/Report/Experiment_05B.pdf) · [Word](../Experiments/Test_05_RLC_50us/Report/Experiment_05B.docx) | [Offline checked](../Experiments/Test_05_RLC_50us) |
| 06 | Synchronous buck converter | [PDF](../Experiments/Test_06_Buck_100us/Report/Experiment_06.pdf) · [Word](../Experiments/Test_06_Buck_100us/Report/Experiment_06.docx) | [MAT/CSV checked](../Experiments/Test_06_Buck_100us) |
| 07 | Boost converter | [PDF](../Experiments/Test_07_Boost_100us/Report/Experiment_07.pdf) · [Word](../Experiments/Test_07_Boost_100us/Report/Experiment_07.docx) | [MAT/CSV checked](../Experiments/Test_07_Boost_100us) |
| 08 | Inverting buck–boost converter | [PDF](../Experiments/Test_08_BuckBoost_100us/Report/Experiment_08.pdf) · [Word](../Experiments/Test_08_BuckBoost_100us/Report/Experiment_08.docx) | [MAT/CSV checked](../Experiments/Test_08_BuckBoost_100us) |
| 09 | Single-phase bipolar inverter | [PDF](../Experiments/Test_09_Inverter_100us/Report/Experiment_09.pdf) · [Word](../Experiments/Test_09_Inverter_100us/Report/Experiment_09.docx) | [MAT/CSV checked](../Experiments/Test_09_Inverter_100us) |
| 10 | Three-phase inverter | [PDF](../Experiments/Test_10_ThreePhase_100us/Report/Experiment_10.pdf) · [Word](../Experiments/Test_10_ThreePhase_100us/Report/Experiment_10.docx) | [MAT/CSV checked](../Experiments/Test_10_ThreePhase_100us) |
| 11 | Instantaneous and fundamental power | [PDF](../Experiments/Test_11_PQ_100us/Report/Experiment_11.pdf) · [Word](../Experiments/Test_11_PQ_100us/Report/Experiment_11.docx) | [MAT/CSV checked](../Experiments/Test_11_PQ_100us) |
| 12 | Predictive direct power control | [PDF](../Experiments/Test_12_DPC_100us/Report/Experiment_12.pdf) · [Word](../Experiments/Test_12_DPC_100us/Report/Experiment_12.docx) | [MAT/CSV checked](../Experiments/Test_12_DPC_100us) |
| 13 | One-step delay compensation | [PDF](../Experiments/Test_13_DPC_Delay_100us/Report/Experiment_13.pdf) · [Word](../Experiments/Test_13_DPC_Delay_100us/Report/Experiment_13.docx) | [MAT/CSV checked](../Experiments/Test_13_DPC_Delay_100us) |
| 12L | Extended controller timing | [PDF](../Experiments/timing/Report/Experiment_12L.pdf) · [Word](../Experiments/timing/Report/Experiment_12L.docx) | [Aggregates reconciled](../Experiments/timing) |

00 records a startup observation. B indicates a separate offline circuit study. 12L contains aggregate timing measurements. The automatic launcher runs IDs 01 and 03 through 13.

[Technical report in Word](Technical_Report.docx) · [User guide in Word](MATLAB_Simulink_Guide.docx) · [Full manifest](../Experiment_Manifest.csv) · [MATLAB file map](../Audit/Entry_Points.csv)

## Controller model previews

These two diagrams are the embedded previews of the historical, configured offline models. The launcher builds the test-specific model from a template. The three Test 13 variants share the same interface.

| Test 12 · Immediate command | Test 13 · Compensated command |
| --- | --- |
| ![Immediate actuation model](figures/test12.png) | ![Model with a pending command and current feedback](figures/test13.png) |

Test 12 applies the selected switch word immediately. Test 13 adds a pending-state feedback path. The compensated controller predicts through that pending word before scoring the next eight possibilities. See the [Test 13 runner](../Experiments/Test_13_DPC_Delay_100us/Test13_DPC_Delay_Auto.m) for the exact equations and switching logic.
