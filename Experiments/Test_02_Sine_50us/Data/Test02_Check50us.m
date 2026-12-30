function Test02_Check50us(mode, rawFile)
% TEST02_CHECK50US  Farhood DPC, MATLAB R2024b.
%   Test02_Check50us           Read the saved capture, no live test.
%   Test02_Check50us('timer')  Optional standalone SLDRT timer check.
%   Test02_Check50us('data', fullPathToMatFile) selects another 50 us run.
% No model edits, kernel reset, or changes to previously saved data.
if nargin < 1, mode = 'data'; end
root = fileparts(mfilename('fullpath'));
if nargin < 2
    rawFile = fullfile(root,'Test02_Jitter_RawData_01.mat');
end
if strcmpi(mode,'timer')
    checkTimers(root);
    return
end
assert(strcmpi(mode,'data'),'Use Test02_Check50us or Test02_Check50us(''timer'').')
assert(isfile(rawFile),'Cannot find the capture: %s',rawFile)
D = load(rawFile,'TimestampData','SineData','ExecTime');
ts = 50;  % microseconds
modelTime = (0:2000)' * (ts*1e-6);
stamp = readSignal(D.TimestampData,modelTime);
sine = readSignal(D.SineData,modelTime);
exec = readSignal(D.ExecTime,modelTime)*1e6;
x = exec(2:end);  % previous-step execution times
assert(all(x >= 0) && any(x>0),'Invalid execution times.')
dt = diff(stamp)*1e6;
assert(all(dt>0),'Timestamp values are not strictly increasing.')
N = numel(dt);
offset = dt - ts;
centered = dt - median(dt);
err = sine - sin(2*pi*50*D.SineData.time(:));
s.source = rawFile;
s.samples = numel(stamp);
s.intervals = N;
s.model_step_us = ts;
s.model_span_s = modelTime(end)-modelTime(1);
s.timestamp_span_s = stamp(end)-stamp(1);
s.span_ratio = s.timestamp_span_s/s.model_span_s;
s.rate_Hz_from_timestamp = 1e6/mean(dt);
s.interval_us = [min(dt), mean(dt), median(dt), max(dt)];
s.near50 = sum(abs(dt-50)<=5);
s.near100 = sum(abs(dt-100)<=10);
s.mean_bias_us = mean(offset);
s.mean_abs_target_error_us = mean(abs(offset));
s.rms_target_error_us = sqrt(mean(offset.^2));
s.std_interval_us = std(dt);
s.P99_abs_median_centered_us = pct99(abs(centered));
s.P99_abs_target_error_us = pct99(abs(offset));
s.max_abs_target_error_us = max(abs(offset));
s.abs_target_error_gt10us = sum(abs(offset)>10);
s.mean_exec_us = mean(x);
s.max_exec_us = max(x);
s.exec_gt_nominal = sum(x>ts);
s.nominal_load_pct = 100*[mean(x),max(x)]/ts;
s.nominal_margin_us = ts-max(x);
s.rmse = sqrt(mean(err.^2));
s.max_abs_sine_error = max(abs(err));
fprintf('\nTEST 02 | Offline audit of saved capture\n%s\n',rawFile)
fprintf('Samples: %d | Intervals: %d\n',s.samples,N)
fprintf('Model span %.9f s | Timestamp span %.9f s | Ratio %.6f\n',...
    s.model_span_s,s.timestamp_span_s,s.span_ratio)
fprintf('Interval min / mean / median / max (us): %.6f / %.6f / %.6f / %.6f\n',s.interval_us)
fprintf('Timestamp rate %.3f Hz | Target 20000 Hz\n',s.rate_Hz_from_timestamp)
fprintf('45 to 55 us: %d/%d | 90 to 110 us: %d/%d\n',s.near50,N,s.near100,N)
fprintf('Mean bias vs 50 us: %+.6f us | Interval SD: %.6f us\n',s.mean_bias_us,s.std_interval_us)
fprintf('P99 absolute fluctuation about median: %.6f us\n',s.P99_abs_median_centered_us)
fprintf('P99 absolute error vs target: %.6f us\n',s.P99_abs_target_error_us)
fprintf('Execution mean / max: %.6f / %.6f us | > 50 us: %d\n',mean(x),max(x),s.exec_gt_nominal)
fprintf('Sine RMSE: %.5g | Max error: %.5g\n',s.rmse,s.max_abs_sine_error)
if abs(median(dt)-ts)>0.1*ts
    fprintf('RATE MISMATCH: Separate systematic offset from jitter.\n')
end
fprintf('The +/-10%% bands are diagnostic only. This is not a deadline test.\n')
outDir = newOutput(root,'Data');
save(fullfile(outDir,'Metrics.mat'),'s','dt','offset','centered')
writetable(table(modelTime(1:end-1),dt,offset,centered,x,'VariableNames',...
    {'ModelStepStart_s','Interval_us','ErrorVs50_us','DeviationFromMedian_us','Execution_us'}),...
    fullfile(outDir,'Intervals.csv'))
fprintf('Saved to %s\n',outDir)
figure('Name','Test 02 | Model time vs Timestamp','Color','w');
tiledlayout(2,2);
nexttile; plot(modelTime,stamp-stamp(1)); hold on; plot(modelTime,modelTime,'--');
xlabel('Model time (s)'); ylabel('Elapsed time (s)'); grid on
legend('Timestamp','Model','Location','best')
nexttile; plot(dt); yline(ts,'r--','50 us'); yline(median(dt),'k:','Median');
xlabel('Interval'); ylabel('Interval (us)'); grid on
nexttile; plot(centered); xlabel('Interval'); ylabel('Deviation from median (us)'); grid on
nexttile; histogram(dt,60); xlabel('Interval (us)'); ylabel('Count'); grid on
exportgraphics(gcf,fullfile(outDir,'Timing.png'),'Resolution',180)
end

function v = readSignal(d,modelTime)
v = d.signals.values(:); t = d.time(:);
assert(numel(v)==numel(modelTime) && all(isfinite(v)) && numel(t)==numel(modelTime) ...
    && all(abs(modelTime-t)<1e-9),'Check sample count or model time grid.')
end

function p = pct99(v)
v = sort(v); p = v(ceil(0.99*numel(v)));
end

function out = newOutput(root,label)
[~,token] = fileparts(tempname);
out = fullfile(root,['Check50_' label '_' char(datetime('now','Format','yyyyMMdd_HHmmss')) '_' token(end-5:end)]);
assert(~isfolder(out),'Output directory already exists.')
mkdir(out);
end

function checkTimers(root)
% Diagnostic only. Do not start a model concurrently.
k = RT.Kernel;
assert(k.isInstalled(),'SLDRT kernel unavailable.')
assert(isempty(k.Timers) && isempty(k.Executables),...
    'Kernel in use. No changes made. Run rtwho and check active models.')
out = newOutput(root,'Timer');
steps = [100 75 50];
fprintf('\nSTANDALONE TIMER | Approximate average tick period, not model jitter\n')
fprintf('Requested_us    Readback_us    Observed_us    Tick_count    Elapsed_s\n')
rows = nan(numel(steps),5);
for j = 1:numel(steps)
    assert(isempty(k.Timers) && isempty(k.Executables),'Kernel busy. Aborting.')
    rows(j,:) = probe(k,steps(j));
    fprintf('%12.3f %14.3f %14.3f %13.0f %12.5f\n',rows(j,:))
    writetable(array2table(rows(1:j,:),'VariableNames',...
        {'Requested_us','Readback_us','Observed_us','Ticks','Elapsed_s'}),...
        fullfile(out,'TimerCheck.csv'))
end
fprintf('Saved to %s\n',out)
rtwho
end

function row = probe(k,us)
% Only the timer created below is destroyed, even on error or Ctrl+C.
tm = createTimer(k);
guard = onCleanup(@()destroy(tm));
tm.Period = us/1e6;
start(tm);
pause(0.1);
period = tm.Period*1e6;
clockID = tic;
a = toc(clockID); n0 = double(tm.Ticks); b = toc(clockID);
pause(1);
c = toc(clockID); n1 = double(tm.Ticks); d = toc(clockID);
elapsed = ((c+d)-(a+b))/2;
assert(n1>n0,'No timer ticks observed.')
row = [us, period, 1e6*elapsed/(n1-n0), n1-n0, elapsed];
end
