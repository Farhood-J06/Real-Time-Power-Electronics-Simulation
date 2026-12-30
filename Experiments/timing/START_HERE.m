% LIVE WORKFLOW: this script starts desktop kernel tests. Use only by explicit choice.
% Run from the extracted folder. Simulated plant only.
run_stability('selftest');
pilotFolder=run_stability(1,1,'pilot');
pilot=readtable(fullfile(pilotFolder,'summary.csv'));
assert(abs(pilot.MeanPeriod_us-100)<1,'Pilot mean period outside 1 percent. Inspect pilot logs before continuing.');
baselineFolder=run_stability(60,3,'baseline');
disp(fullfile(baselineFolder,'summary.csv'));
