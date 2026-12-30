Farhood DPC | Alborz HIL Lab  /  Test 13  /  Delay compensation in FCS-DPC
==============================================================

Same simulated grid and reference steps as described below. Grid 3 V phase RMS at 50 Hz, DC 12 V, 10 ohm + 20 mH.

p steps from 0.5 to 1 W at 30 ms and q from 0 to 0.3 var at 60 ms. Compare Instant, Delayed (one tick ignored) and Comp (k+2 prediction). The modeled 100 us actuation delay is separate from measured jitter. Each mode runs three cases.

RUN THIS FOLDER ALONE
Set MATLAB Current Folder to the folder containing this README.
Start with these two lines for an offline check.

    clc;
    Test13_DPC_Delay_Auto('offline');

Optional live execution. This starts kernel work.

    clc;
    Test13_DPC_Delay_Auto('all');

FILES
Test13_DPC_Delay_Auto.m   Entry point, model setup, capture, analysis and plots.
templates/T13_Base.slx             Offline source diagram.
templates/T13_Base_RT.slx          Kernel source with execution timing.
templates/T13_Base_RT_Jitter.slx   Kernel source with timestamp logging.
README.txt                         This guide.

The base diagram contains an RC placeholder and logging blocks. The runner
configures a working copy for this experiment before simulation.
Run the .m file first. To inspect the final circuit, open the generated
SLX under results. Keep templates/ beside the script. No other test or
root script is required. Avoid adding results or templates to the path.

REQUIREMENTS
Use a short, writable local folder and extract all files before running.
The reference environment is MATLAB R2024b with Simulink on 64-bit Windows.
Offline simulation uses no real-time kernel. Full runs need Simulink Desktop
Real-Time, its installed kernel and a working sldrt.tlc build setup with
Simulink Coder. Tests 12 and 13 also use the MATLAB Function block and
Stateflow API (sfroot). Other releases and operating systems are unverified.
The circuits and grid are simulated. No physical I/O or board is used.

MODES
Pass one quoted mode to Test13_DPC_Delay_Auto.
offline   Run a normal Simulink simulation.
rt        Run in the Desktop Real-Time kernel and log execution time.
jitter    Run in the kernel with execution time and Timestamp signals.
all       Start a new batch with offline, rt and jitter in sequence.
resume    Continue the newest plan, skipping validated captures.
report    Recreate the summary for the newest finished batch without running models.

A single mode creates a separate batch. To compare three modes, use 'all'.
If a single-mode batch finished last, 'report' describes that batch.
Use 'resume' before starting any other batch. Start fresh after editing the code.

RESULTS AND RECOVERY
Each invocation that collects data writes results/Batch_<time>/ locally.
Plan.mat records the modes. Validated.mat marks a completed capture.
The mode folders contain the configured SLX, Raw.mat, Analysis.mat,
Samples.csv and Summary.txt. Finished.mat marks a finished batch.
Report_<time>/ contains CopyMe.txt, detailed output and PNG plots.
A sibling ZIP packages the report. Keep the experiment folder for reruns.
Check the batch error log if the run stops. A kernel failure may require
closing an active external simulation before resuming. No kernel reset is
performed by these scripts. Never run two kernel jobs at once.

INTERPRETATION
Each capture covers 0 to 100 ms inclusive at a 100 us nominal step.
1001 samples give 1000 intervals. Numerical checks use model time.
Execution time is reported for the preceding step. Jitter uses differences
of the timestamp signal minus 100 us. Separate runs do not establish a
hard real-time deadline guarantee. Timing varies by machine and load.
