# Desktop real-time simulation of power converters

**Farhood Jahanian · Alborz Seifaei**

MATLAB R2024b · Simulink · Simulink Desktop Real-Time · Windows 11

How much does one sample of actuation delay cost a predictive power controller? And does a desktop actually keep pace with the configured simulation step? This repository separates those questions using simulated electrical signals, recorded execution times and kernel timestamps.

[Technical report](Documentation/Technical_Report.pdf) · [MATLAB guide](Documentation/MATLAB_Simulink_Guide.pdf) · [All 18 reports](Documentation/Experiments.md) · [Data and methods](Documentation/Evidence.md) · [Citation](CITATION.cff)

![Reactive power after a reference change in the simulated controller. Compensation reduced full-record active and reactive tracking RMSE by 31.46 and 50.47 percent.](Documentation/figures/control.svg)

**Scope.** The controller and electrical plant run on the same desktop. The control delay is a software queue. No physical control board, converter I/O or hardware-in-the-loop validation is claimed.

## What the experiments show

| Question | Observation | Evidence |
| --- | --- | --- |
| Does predicting through a queued command help? | Over 100 ms, compensated active-power RMSE fell from 0.12033 to 0.08247 W. Reactive-power RMSE fell from 0.12688 to 0.06285 var. | [Test 13](Experiments/Test_13_DPC_Delay_100us/Report/Experiment_13.pdf) · [All windows](Audit/Tracking.csv) |
| Did the 50 µs sine run reach 20 kHz? | The mean timestamp interval was 99.98132 µs, about 10.002 kHz. A separate retest gave 99.98646 µs. | [Test 02](Experiments/Test_02_Sine_50us/Report/Experiment_02.pdf) · [Timer trials](Audit/Timer_Check.csv) |
| How repeatable was RLC timing? | The first run had a 337.116 µs gap. Peak absolute errors in three later trials were 2.646, 10.376 and 17.049 µs. | [Test 05](Experiments/Test_05_RLC_100us/Report/Experiment_05.pdf) |
| Does fast average computation guarantee deadlines? | The three extended runs contain 221 intervals of at least 200 µs and four computations over 100 µs. | [Test 12L](Experiments/timing/Report/Experiment_12L.pdf) · [Run summaries](Experiments/timing/runs.csv) |

## Start with an offline experiment

Extract or clone the full repository to a short writable path. From the repository root in MATLAB, run the following commands.

```matlab
cd Experiments
reports = run_all('offline', [1]);
disp(reports{1})
```

This runs a 50 Hz sine wave on a 100 µs model grid. Open the returned text report and inspect the new `results` directory. From the same folder, try `run_all('offline',[12 13])` for direct power control, or `run_all('offline')` for the whole automatic suite. Avoid adding the entire tree to the MATLAB path.

- **Offline** requires MATLAB and Simulink. The DPC runners use MATLAB Function blocks and the Stateflow API. See the [installation and mode guide](Documentation/MATLAB_Simulink_Guide.pdf).
- **Live desktop runs** require a compatible Simulink Desktop Real-Time kernel, Simulink Coder and working target build setup. The modes `rt`, `jitter` and `all` start kernel work. The timing folder's `START_HERE.m` also starts live experiments. Confirm that the kernel is idle before proceeding.
- **Test 02** has a separate [saved-data checker](Experiments/Test_02_Sine_50us/Data/Test02_Check50us.m). Its 50 µs request is intentionally outside the 100 µs batch launcher.

## Reproduce the analysis without MATLAB

In a fresh Python 3.12 environment, run these commands from the root. The first uses only the standard library. The analysis reads archived measurements and leaves any new MATLAB batches out of the comparison.

```sh
python Audit/verify.py
python -m pip install -r requirements.txt
python Audit/validate.py
```

The second script recomputes 61 short records, eight offline datasets, 48 timer readings and three long-run summaries. It also checks 506 published decimal values against the [13 source PDFs](Experiments/docs/reports). See [reproduction details](Documentation/Evidence.md) for formulas, dependencies, tolerances and instructions to rebuild the English reports.

## Explore the experiments

| Study | Coverage | Starting point |
| --- | --- | --- |
| Signal and passive networks | Sine, RC, RL and RLC at 100 and 50 µs. The 50 µs circuit files support offline comparisons only. | [Offline study](Audit/Offline_Study.csv) |
| Switched converters | Buck, boost and inverting buck–boost at 500 Hz PWM | [Buck](Experiments/Test_06_Buck_100us/Report/Experiment_06.pdf) · [Boost](Experiments/Test_07_Boost_100us/Report/Experiment_07.pdf) · [Buck–boost](Experiments/Test_08_BuckBoost_100us/Report/Experiment_08.pdf) |
| Inverter and power | Bipolar bridge, three-phase floating star, instantaneous and fundamental power | [Inverter](Experiments/Test_09_Inverter_100us/Report/Experiment_09.pdf) · [Three phases](Experiments/Test_10_ThreePhase_100us/Report/Experiment_10.pdf) · [Power](Experiments/Test_11_PQ_100us/Report/Experiment_11.pdf) |
| Predictive control | Eight switching words, immediate actuation, ignored delay and compensation | [Controller](Experiments/Test_12_DPC_100us/Report/Experiment_12.pdf) · [Delay study](Experiments/Test_13_DPC_Delay_100us/Report/Experiment_13.pdf) |
| Extended timing | Three 60 s runs, 600,000 intervals per trial | [One-second blocks](Experiments/timing/seconds.csv) |

![Peak absolute interval error in each one-second block, across three separate 60-second control runs.](Documentation/figures/timing.svg)

Timing here refers to a particular recorded desktop session. The three longer runs supply block and run summaries only. The 42 reported gaps of at least 1 ms are included within the 221 gaps of at least 200 µs. Raw vectors for the extended runs are unavailable.

## Credits and reuse

Farhood Jahanian and Alborz Seifaei collaborated on this project. The original reports use the Farhood DPC name. The supplied portable distribution credits Alborz Seifaei under Alborz HIL Lab. This edition preserves those contributions without assigning individual trial operators.

Please cite the [software record](CITATION.cff) and identify the experiment ID and commit used. Read the [rights notice](NOTICE.md) before redistribution. Corrections can follow the [contribution guide](CONTRIBUTING.md).
