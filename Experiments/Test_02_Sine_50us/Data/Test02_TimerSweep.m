function Test02_TimerSweep
% Farhood DPC - standalone SLDRT frequency check, R2024b.
% Run only when no Simulink model is running or connected.
% One disposable timer per measurement. No changes to the kernel settings.
% This tests the average tick rate, not the jitter of a model.
root = fileparts(mfilename('fullpath'));
k = RT.Kernel;
assert(k.isInstalled(),'SLDRT kernel unavailable.')
assert(isempty(k.Timers) && isempty(k.Executables),...
    'Kernel busy. No changes made. Check rtwho before trying again.')
out = newOutput(root,'Sweep');
periods = [200 150 125 110 100 90 75 50];
orders = [periods; fliplr(periods); periods([5 1 7 3 8 4 2 6])];
observed = nan(size(orders));
rows = nan(numel(orders),6);
m = 0;
fprintf('Standalone average periods | times in microseconds\n')
fprintf('Saving each reading in %s\n',out)
for pass = 1:size(orders,1)
    fprintf('Pass %d of %d\n',pass,size(orders,1))
    for j = 1:numel(periods)
        assert(isempty(k.Timers) && isempty(k.Executables),...
            'Timer or model already in use. Stopped the check.')
        us = orders(pass,j);
        result = probe(k,us);
        m = m+1;
        rows(m,:) = [pass result];
        observed(pass,periods==us) = result(3);
        fprintf('Requested %3d | Readback %8.3f | Observed %8.3f\n',result(1:3))
        writetable(array2table(rows(1:m,:),'VariableNames',...
            {'Pass','Requested_us','Readback_us','Observed_us','Ticks','Elapsed_s'}),...
            fullfile(out,'Measurements.csv'))
    end
end
v = median(observed,1);
summary = table(periods(:),v(:),min(observed,[],1)',max(observed,[],1)',...
    (1e3./v(:)),100*(v(:)./periods(:)-1),...
    'VariableNames',{'Requested_us','Median_us','Min_us','Max_us','Rate_kHz','Error_pct'});
writetable(summary,fullfile(out,'Summary.csv'))
disp('=== TIMER SWEEP SUMMARY (3 trials each) ===')
disp(summary)
fprintf('Results: %s\n',out)
rtwho
end

function out = newOutput(root,label)
[~,token] = fileparts(tempname);
out = fullfile(root,['Check50_' label '_' char(datetime('now','Format','yyyyMMdd_HHmmss')) '_' token(end-5:end)]);
assert(~isfolder(out),'Output directory already exists.')
mkdir(out);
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
pause(0.7);
c = toc(clockID); n1 = double(tm.Ticks); d = toc(clockID);
elapsed = ((c+d)-(a+b))/2;
assert(n1>n0,'No timer ticks observed.')
row = [us, period, 1e6*elapsed/(n1-n0), n1-n0, elapsed];
end
