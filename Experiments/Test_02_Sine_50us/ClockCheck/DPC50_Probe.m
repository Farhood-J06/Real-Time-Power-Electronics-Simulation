function DPC50_Probe(mode)
% DPC50_Probe('timer')   Check a free kernel with disposable timers only.
% DPC50_Probe('verify')  Recheck timers, then run a 50 us sine if eligible.
% DPC50_Probe('offline20') Simulate 20 us in model time only, no kernel.
% Targets R2024b on Windows. Does not reset the kernel or change OS settings.
clc;
if nargin==0, mode='offline20'; end
mode=validatestring(mode,{'timer','verify','offline20'});
here=fileparts(mfilename('fullpath'));
tag=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
out=fullfile(here,'results',['Check_' tag]);
assert(~isfolder(out),'Duplicate timestamp. Retry in a second.');
[ok,reason]=mkdir(out);assert(ok,'%s',reason);
dest=fullfile(out,'CopyMe.txt');
msg=sprintf('===== DPC | CLOCK CHECK | %s | %s =====\nMATLAB %s | %s\n',...
    upper(mode),tag,version,computer);
stage='startup';
try
    if strcmp(mode,'offline20')
        stage='20 us offline simulation';
        run=oneRun('offline',here,out);
        A=load(fullfile(run,'Analysis.mat'),'result');
        msg=[msg sprintf(['OFFLINE ONLY | Ts=20 us | 5001 samples | 50 Hz sine | 0.1 s model time\n' ...
            'RMSE %.5g | peak error %.5g | No wall-clock rate inferred.\n'], ...
            A.result.rmse,A.result.maxErr)];
    else
        stage='system information';
        msg=[msg platformInfo()];
        writeText(dest,msg);
        stage='SLDRT kernel query';
        k=RT.Kernel;
        assert(k.isInstalled(),'No Desktop Real-Time kernel was detected.');
        msg=[msg sprintf('SLDRT kernel %s | Version matches toolbox %d\n',mat2str(k.Version),k.isCurrent())];
        msg=[msg sprintf('Kernel clock at rest: %s | BaseClockPeriod raw %s | HW frequency raw %s\n', ...
            prop(k,'HWClockProvider'),prop(k,'BaseClockPeriod'),prop(k,'HWClockFrequency'))];
        writeText(dest,msg);
        assert(k.isCurrent(),'Kernel/toolbox versions differ. No timers started.');
        stage='kernel idle check';
        checkIdle(k);
        stage='timer sweep';
        req=[125 100 95 90 75 60 50];
        seq=[req;fliplr(req);req([2 7 3 6 1 4 5])];
        result=nan(numel(seq),9); n=0;
        names={'Pass','Requested_us','Readback_us','Observed_us','Ticks','Elapsed_s',...
            'ReadWindow_us','BaseClockRaw','HWClockFreqRaw'};
        fprintf('Timer only: 21 readings. Keep MATLAB idle until done.\n');
        assert(strcmpi(pause('query'),'on'),'MATLAB pause is disabled. Enable pause and retry.');
        for pass=1:3
            for col=1:numel(req)
                checkIdle(k);
                us=seq(pass,col);
                [sample,provider]=measure(k,us);
                n=n+1;
                result(n,:)=[pass sample];
                if n==1 || (pass==1 && ismember(us,[100 50]))
                    msg=[msg sprintf('Running at request %g us | %s | BaseClockPeriod raw %.12g | HW frequency raw %.12g\n',...
                        us,provider,sample(7),sample(8))]; %#ok<AGROW>
                    writeText(dest,msg);
                end
                fprintf('%2d/21  request %3d us   observed %.4f us\n',n,us,sample(3));
                T=array2table(result(1:n,:),'VariableNames',names);
                writetable(T,fullfile(out,'Measurements.csv'));
            end
        end
        checkIdle(k);
        stage='summarize';
        [summary,eligible]=classifyRates(T,req,out);
        msg=[msg summary]; writeText(dest,msg);
        if eligible && strcmp(mode,'verify')
            stage='50 us sine with timestamp';
            checkIdle(k);
            run=oneRun('jitter',here,out);
            A=load(fullfile(run,'Analysis.mat'),'result','samples');
            z=A.result;
            dt=diff(A.samples.Elapsed_s)*1e6;
            assert(numel(dt)==2000,'Unexpected number of intervals.');
            msg=[msg sprintf(['SINE | nominal 50 us | 2000 intervals | nominal span 100 ms\n' ...
                'Span %.6f ms | actual rate %.5f kHz | mean dt %.6f us\n' ...
                'Min / median / max dt %.4f / %.4f / %.4f us | non-increasing %d\n' ...
                'RMS error vs 50 %.4f us | P99 abs %.4f us | max abs %.4f us | abs >5 us %d\n' ...
                'Execution mean %.4f us | peak %.4f us | >50 us %d | sine RMSE %.3e\n'],...
                z.span*1e3,z.rate/1e3,mean(dt),min(dt),median(dt),max(dt),z.noninc,...
                z.jRms,z.j99,z.jMax,z.j5,z.eMean,z.eMax,z.over,z.rmse)];
            if all(dt>0) && abs(mean(dt)-50)<=0.5 && abs(median(dt)-50)<=0.5
                msg=[msg sprintf('SINE RATE: within 1%% for this capture only. Check tails separately.\n')];
            else
                msg=[msg sprintf('SINE RATE: mismatch or invalid timestamps. Do not claim 20 kHz.\n')];
            end
        elseif eligible
            msg=[msg sprintf('For a real model check, next run DPC50_Probe(''verify'').\n')];
        else
            msg=[msg sprintf('50 us model skipped. No speed claim. See Measurements.csv.\n')];
        end
        msg=[msg sprintf('Screening only. No deadline guarantee. No 20 us real-time job requested.\n')];
    end
catch ME
    msg=[msg sprintf('STOPPED during %s | %s\n%s\n',stage,ME.identifier,ME.message)];
    writeText(fullfile(out,'Error.txt'),getReport(ME,'extended','hyperlinks','off'));
end
writeText(dest,msg);
drawnow; clc;
fprintf('%s\nSaved: %s\n',msg,dest);
end

function s=platformInfo()
s='';
if ~ispc, return; end
% These queries deliberately omit account names, machine IDs and serial numbers.
try
    key='SOFTWARE\Microsoft\Windows NT\CurrentVersion';
    s=sprintf('Windows %s build %s | %s\n',winqueryreg('HKEY_LOCAL_MACHINE',key,'DisplayVersion'),...
        winqueryreg('HKEY_LOCAL_MACHINE',key,'CurrentBuild'),...
        strtrim(winqueryreg('HKEY_LOCAL_MACHINE','HARDWARE\DESCRIPTION\System\CentralProcessor\0','ProcessorNameString')));
catch
    s=sprintf('Windows build information unavailable\n');
end
try
    [rc,v]=system(['powershell.exe -NoProfile -NonInteractive -Command "' ...
      '$ErrorActionPreference=''Stop''; try { $h=(Get-CimInstance Win32_ComputerSystem -OperationTimeoutSec 5).HypervisorPresent; ' ...
      'Write-Output (''HypervisorPresent=''+$h) } catch { Write-Output ''HypervisorPresent=unknown'' }; ' ...
      'try { $g=Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -OperationTimeoutSec 5; ' ...
      'Write-Output (''VBSstatus=''+$g.VirtualizationBasedSecurityStatus+'' | ServicesRunning=''+($g.SecurityServicesRunning -join '','')) ' ...
      '} catch { Write-Output ''VBSstatus=unknown'' }"']);
    if rc==0, s=[s strtrim(v) newline]; end
catch
    s=[s 'Hypervisor/VBS status unavailable' newline];
end
end

function txt=prop(obj,name)
try
    value=obj.(name);
    if isnumeric(value), txt=mat2str(value,12); else, txt=char(string(value)); end
    if isempty(txt), txt='unknown'; end
catch
    txt='unknown';
end
end

function checkIdle(k)
assert(isempty(k.Timers) && isempty(k.Executables) && isempty(k.Drivers),...
    'Kernel busy. Existing jobs left untouched. Inspect rtwho before retrying.');
end

function [sample,provider]=measure(k,us)
timerObj=createTimer(k);
guard=onCleanup(@()destroy(timerObj));
timerObj.Period=us/1e6;
start(timerObj);
pause(0.10);
provider=prop(k,'HWClockProvider');
base=str2double(prop(k,'BaseClockPeriod'));
freq=str2double(prop(k,'HWClockFrequency'));
readback=timerObj.Period*1e6;
ref=tic;
a=toc(ref); t0=double(timerObj.Ticks); b=toc(ref);
pause(0.75);
c=toc(ref); t1=double(timerObj.Ticks); d=toc(ref);
elapsed=((d+c)-(b+a))/2;
assert(t1>t0 && elapsed>0.5,'Invalid measurement window or stalled timer.');
sample=[us readback 1e6*elapsed/(t1-t0) t1-t0 elapsed 1e6*((b-a)+(d-c)) base freq];
end

function [s,good]=classifyRates(T,req,out)
s=sprintf('Requested | Readback | Median | Min | Max (us) | Rate (kHz) | Error (%%)\n');
rows=nan(numel(req),7);
for i=1:numel(req)
    ix=T.Requested_us==req(i);
    v=T.Observed_us(ix);
    assert(numel(v)==3 && all(isfinite(v)) && all(v>0),'Invalid rate data.');
    m=median(v);
    rows(i,:)=[req(i) median(T.Readback_us(ix)) m min(v) max(v) 1000/m 100*(m/req(i)-1)];
    s=[s sprintf('%5d   %8.3f  %9.4f  %9.4f  %9.4f  %9.4f  %+8.3f\n',rows(i,:))]; %#ok<AGROW>
end
writetable(array2table(rows,'VariableNames',{'Requested_us','Readback_us','Median_us',...
    'Min_us','Max_us','Rate_kHz','Error_pct'}),fullfile(out,'Summary.csv'));
ok=T.ReadWindow_us < 0.005*T.Elapsed_s*1e6;
track=abs(T.Observed_us./T.Requested_us-1)<=0.01;
readOK=abs(T.Readback_us./T.Requested_us-1)<=0.01;
slow=T.Requested_us>=100;
fast=T.Requested_us<100;
target=T.Requested_us==50;
good=false;
if ~all(ok)
    verdict='INCONCLUSIVE | Tick read windows too wide. Repeat while idle.';
elseif ~all(track(slow) & readOK(slow))
    verdict='BASELINE ISSUE | Review 100 and 125 us before 50 us.';
elseif all(track(target) & readOK(target))
    verdict='50 US TIMER RATE WITHIN 1 PERCENT | All three trials. Model still needs timestamps.';
    good=true;
elseif all(abs(T.Observed_us(fast)-100)<=2) && all(readOK(fast))
    verdict='100 US PLATEAU | Requests below 100 accepted but observed near 100 us without a model.';
elseif ~all(readOK)
    verdict='READBACK MISMATCH | Timer did not report all requested settings.';
else
    verdict='OTHER RATE MISMATCH | Inspect individual trials and active clock.';
end
s=[s sprintf('RESULT: %s\n',verdict)];
end

function dirRun=oneRun(mode,templates,root)
switch mode
    case 'offline', suffix=''; N=5001; step=2e-5;
    case 'jitter', suffix='_RT_Jitter'; N=2001; step=5e-5;
    otherwise, error('Unknown capture mode.');
end
isRT=~strcmp(mode,'offline'); withTS=strcmp(mode,'jitter');
src=fullfile(templates,['Probe' suffix '.slx']);
assert(isfile(src),'Missing template: %s',src);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
dirRun=fullfile(root,stamp(10:end));
assert(~isfolder(dirRun),'This run folder already exists. Retry in a second.');
mkdir(dirRun);
fprintf('\n=== DPC CLOCK CHECK | Sine | %s ===\n%s\n',upper(mode),dirRun);
prev=pwd; restore=onCleanup(@()cd(prev));
cd(dirRun);
mdl=['CLK' suffix '_' stamp(10:end)];
assert(~bdIsLoaded(mdl),'Generated model name is already in use.');
dest=fullfile(dirRun,[mdl '.slx']);
stage='create sine model copy';
try
    copyfile(src,dest);
    load_system(dest);
    release=onCleanup(@()closeOwnModel(mdl));
    if isRT
        % Resolve the library folder on this installation, never on the author's PC.
        lib=fullfile(matlabroot,'toolbox','sldrt','lib',computer('arch'));
        assert(isfolder(lib),'Desktop Real-Time libraries unavailable. Use offline20 for model time only.');
        if ~strcmp(get_param(mdl,'TargetPreCompLibLocation'),lib)
            set_param(mdl,'TargetPreCompLibLocation',lib);
        end
    end
    cfg=struct('Ts',step,'f',50,'N',N,'mode',mode);
    stage='configure unit sine';
    set_param(mdl,'StopTime','0.1','StartTime','0', ...
        'SolverType','Fixed-step','Solver','FixedStepDiscrete','FixedStep',num2str(step,17));
    set_param([mdl '/Sine Wave'],'Amplitude','1','Bias','0','Frequency','2*pi*50', ...
        'Phase','0','SampleTime',num2str(step,17));
    stage='configure scope logging';
    % Use unique workspace names. An old scope value cannot be a new capture.
    names={['ClockCheck_V_' stamp],['ClockCheck_E_' stamp],['ClockCheck_T_' stamp]};
    names=names(1:1+double(isRT)+double(withTS));
    scopes={'Scope','Scope1','Scope2'};
    for k=1:numel(names)
        assert(~present(names{k}),'Workspace name collision: %s',names{k});
        if ~isRT
            % Original offline Scope is display-only. Capture explicit time and data.
            load_system('simulink');
            add_block('simulink/Sinks/To Workspace',[mdl '/SineLog'], ...
                'VariableName',names{k},'SaveFormat','Structure With Time', ...
                'MaxDataPoints','inf','Decimation','1','Position',[184 101 311 137]);
            add_line(mdl,'Sine Wave/1','SineLog/1','autorouting','on');
            continue
        end
        sc=get_param([mdl '/' scopes{k}],'ScopeConfiguration');
        sc.DataLogging=true;
        if isprop(sc,'DataLoggingLimitDataPoints'), sc.DataLoggingLimitDataPoints=false; end
        sc.DataLoggingVariableName=names{k};
        assert(strcmp(sc.DataLoggingVariableName,names{k}),'Scope name did not change.');
    end
    if isRT
        assert(strcmpi(get_param(mdl,'SystemTargetFile'),'sldrt.tlc'), ...
            'Expected the Desktop Real-Time kernel configuration.');
        set_param(mdl,'SimulationMode','external','ReturnWorkspaceOutputs','off');
        dur=get_param(mdl,'ExtModeTrigDuration');
        if str2double(string(dur))~=N
            if isnumeric(dur), set_param(mdl,'ExtModeTrigDuration',N);
            else, set_param(mdl,'ExtModeTrigDuration',num2str(N)); end
        end
        assert(str2double(string(get_param(mdl,'ExtModeTrigDuration')))==N, ...
            'Invalid external trigger length.');
    else
        set_param(mdl,'SimulationMode','normal','ReturnWorkspaceOutputs','on');
    end
    assert(strcmp(get_param(mdl,'Solver'),'FixedStepDiscrete') && ...
        abs(str2double(get_param(mdl,'FixedStep'))-cfg.Ts)<1e-14);
    save_system(mdl);
    fprintf('Sine ready | 50 Hz | %g us | %d samples expected\n',step*1e6,N);
    if ~isRT
        stage='offline simulation';
        simOut=sim(mdl,'ReturnWorkspaceOutputs','on');
        raw=struct('SineData',simOut.get(names{1}));
    else
        stage='Desktop Real-Time kernel check';
        rtwho
        ensureIdle(10);
        stage='build Desktop Real-Time application';
        open_system(mdl);
        fprintf('Building %s ...\n',mdl);
        slbuild(mdl);
        assert(strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            strcmpi(get_param(mdl,'SystemTargetFile'),'sldrt.tlc'), ...
            'The external target has changed. No simulation started.');
        stage='connect to the real-time application';
        fprintf('Connecting to Desktop Real-Time ...\n');
        set_param(mdl,'SimulationCommand','connect');
        drawnow;
        stage='run and collect external mode logs';
        fprintf('Starting kernel run ...\n');
        set_param(mdl,'SimulationCommand','start');
        timerStart=tic;
        while toc(timerStart)<45
            drawnow; pause(0.05);
            if strcmp(get_param(mdl,'SimulationStatus'),'stopped') && ...
                    all(cellfun(@present,names)), break; end
        end
        raw=struct; keys={'SineData','ExecTime','TimestampData'};
        for k=1:numel(names)
            if present(names{k}), raw.(keys{k})=evalin('base',names{k}); end
        end
        if numel(fieldnames(raw))~=numel(names) || ...
                ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
            save('Partial.mat','raw','cfg','names');
            error('ClockCheck:Capture','State %s. Received %d of %d logs. See Partial.mat.', ...
                get_param(mdl,'SimulationStatus'),numel(fieldnames(raw)),numel(names));
        end
    end
    stage='save raw data';
    save('Raw.mat','-struct','raw');
    fprintf('Raw data saved: %s\n',fullfile(dirRun,'Raw.mat'));
    clear release
    if isRT
        for k=1:numel(names)
            evalin('base',['clear ' names{k}]);
        end
    end
    stage='validate and analyze';
    [result,samples,summary]=analyze(raw,cfg);
    fprintf('%s\n',summary);
    writeText('Summary.txt',summary);
    writetable(samples,'Samples.csv');
    save('Analysis.mat','result','samples','summary','cfg','src');
    fprintf('DONE | %s\n',dirRun);
catch ME
    info=sprintf('DPC CLOCK CHECK | %s | %s\n%s\n%s\n',mode,stage,dirRun, ...
        getReport(ME,'extended','hyperlinks','off'));
    writeText('Error.txt',info);
    fprintf(2,'Failed at %s. Details: %s\n',stage,fullfile(dirRun,'Error.txt'));
    rethrow(ME)
end
end

function yes=present(n)
yes=evalin('base',['exist(''' n ''',''var'')==1']);
end

function ensureIdle(limit)
k=RT.Kernel;
assert(k.isInstalled,'Desktop Real-Time kernel is not installed.');
clock=tic;
while ~isempty(k.Executables) || ~isempty(k.Timers)
    if toc(clock)>limit
        error('ClockCheck:Busy','Another kernel job or timer is active. It was left untouched. Run rtwho.');
    end
    drawnow; pause(0.2);
end
end

function closeOwnModel(mdl)
if ~bdIsLoaded(mdl), return; end
try
    if ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','stop');
        timerStop=tic;
        while toc(timerStop)<5 && ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
            drawnow; pause(0.1);
        end
    end
catch ME
    warning('ClockCheck:Stop','%s',ME.message);
end
try
    if strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','disconnect');
        drawnow;
    end
    close_system(mdl,0);
catch ME
    warning('ClockCheck:Close','%s',ME.message);
end
end

function [z,data,msg]=analyze(raw,c)
n=c.N; y=readLog(raw.SineData,c); t=(0:n-1)'*c.Ts;
ref=sin(2*pi*c.f*t); err=y-ref;
% The endpoint repeats the first phase. Use five complete cycles for RMS/DC.
v=y(1:end-1);
z.mode=c.mode; z.N=n; z.rmse=sqrt(mean(err.^2)); z.maxErr=max(abs(err));
z.rms=sqrt(mean(v.^2)); z.dc=mean(v); z.peak=max(abs(v));
z.amplitude=2*abs(mean(v.*exp(-2i*pi*c.f*t(1:end-1))));
data=table(t,y,ref,err,'VariableNames',{'ModelTime_s','Sine','Reference','Error'});
msg=sprintf('%-10s %10.7f %10.7f %+.3e  %.3e  %.3e\n', ...
    c.mode,z.rms,z.amplitude,z.dc,z.rmse,z.maxErr);
if strcmp(c.mode,'offline'),return;end
et=readLog(raw.ExecTime,c)*1e6;
assert(all(et>=0),'Negative execution time in raw file.');
% The initial reading reports no previous execution. Never drop later zeros.
e=et(2:end); budget=c.Ts*1e6;
data.PreviousExecution_us=[NaN;e];
z.eMean=mean(e);z.eMax=max(e);z.load=100*z.eMean/budget;
z.over=sum(e>budget); q=rankPct(e); z.e99=q(2);
msg=[msg sprintf(['\n--- EXECUTION | %d steps, us ---\n' ...
    'Mean %.6f | min %.6f | max %.6f | median %.6f | sample SD %.6f\n' ...
    'P95 %.6f | P99 %.6f | P99.9 %.6f\n' ...
    'Mean load %.6f %% | peak load %.6f %% | nominal margin %.6f us\n' ...
    'Execution > Ts = %d | nominal step comparison only\n'], ...
    numel(e),mean(e),min(e),max(e),median(e),std(e),q(1),q(2),q(3), ...
    z.load,100*z.eMax/budget,budget-z.eMax,z.over)];
if ~strcmp(c.mode,'jitter')
    msg=[msg sprintf('No Timestamp in this run. Actual rate and jitter are unmeasured.\n')];
    return;
end
ts=readLog(raw.TimestampData,c);
% Timestamp SIGNAL values, not the scope model-time axis.
d=diff(ts)*1e6; j=d-budget; a=abs(j); q=rankPct(a);
data.Timestamp_s=ts; data.Interval_us=[NaN;d]; data.Jitter_us=[NaN;j];
z.noninc=sum(d<=0); z.meanInterval=mean(d); z.rate=NaN;
if z.noninc==0, z.rate=1e6/mean(d); end
z.jRms=sqrt(mean(j.^2));z.jMax=max(a);
z.j99=q(2); z.dtMin=min(d); z.dtMax=max(d); z.j5=sum(a>5); z.j100=sum(a>budget);
z.bias=mean(j); z.span=ts(end)-ts(1); z.drift=sum(j);
data.Elapsed_s=ts-ts(1); data.AccumulatedError_us=[0;cumsum(j)];
msg=[msg sprintf(['\n--- TIMESTAMP | %d intervals, us ---\n' ...
    'Span %.12f s | mean rate %.4f Hz | non-increasing %d\n' ...
    'Interval min %.6f | mean %.6f | median %.6f | max %.6f\n' ...
    'Jitter = interval - %.3f us | mean %+.6f | mean abs %.6f\n' ...
    'Min %+.6f | max %+.6f | max abs %.6f | max relative %.6f %%\n' ...
    'Sample SD %.6f | RMS %.6f | peak-to-peak %.6f | total deviation %+.6f\n' ...
    'Absolute jitter P95 %.6f | P99 %.6f | P99.9 %.6f\n' ...
    'Counts above 1/2/5/10/20 us = %d / %d / %d / %d / %d\n' ...
    'Thresholds describe interval errors only. No deadline verdict.\n'], ...
    numel(d),ts(end)-ts(1),z.rate,z.noninc,min(d),mean(d),median(d),max(d), ...
    budget,mean(j),mean(a),min(j),max(j),z.jMax,100*z.jMax/budget, ...
    std(j),z.jRms,max(j)-min(j),sum(j),q(1),q(2),q(3), ...
    sum(a>1),sum(a>2),sum(a>5),sum(a>10),sum(a>20))];
if z.noninc>0
    msg=[msg sprintf('WARNING: non-increasing timestamps. Do not interpret as valid jitter.\n')];
elseif abs(z.meanInterval/budget-1)>0.01
    msg=[msg sprintf('CHECK RATE: mean period differs by >1%%. Separate bias from jitter.\n')];
end
end

function v=readLog(s,c)
assert(isstruct(s) && isfield(s,'time') && isfield(s,'signals') && ...
    isscalar(s.signals),'Expected one Scope signal saved as Structure With Time.');
t=double(s.time(:)); v=double(s.signals.values(:));
assert(numel(v)==c.N && numel(t)==c.N && isreal(v) && ...
    all(isfinite(v)) && all(isfinite(t)) && max(abs(t-(0:c.N-1)'*c.Ts))<1e-10, ...
    'Expected %d points on the nominal time grid, received %d. Check Raw.mat.',c.N,numel(v));
end

function q=rankPct(x)
x=sort(x(:));
q=x(ceil(numel(x)*[0.95 0.99 0.999]));
end

function writeText(file,msg)
fid=fopen(file,'wt');
assert(fid>=0,'Cannot write %s',file);
cleanup=onCleanup(@()fclose(fid));
fprintf(fid,'%s',msg);
end
