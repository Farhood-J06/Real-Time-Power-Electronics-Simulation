% Public edition by Farhood Jahanian and Alborz Seifaei. Default mode is offline.
function outFile=Test04_RL_Auto(mode)
% Test 04 | RL current | 100 us | simulated plant only.
% Test04_RL_Auto('all') runs offline, RT and jitter in one fresh batch.
% Use 'offline', 'rt' or 'jitter' for a single mode. See README.txt.
% 'resume' continues the latest plan. 'report' reads a completed batch.
clc;
if nargin==0, mode='offline'; end
mode=validatestring(mode,{'all','offline','rt','jitter','resume','report'});
srcM=[mfilename('fullpath') '.m'];
here=fileparts(srcM);
root=fullfile(here,'results');
modes={'offline','rt','jitter'};
files={'T04_Base.slx','T04_Base_RT.slx','T04_Base_RT_Jitter.slx'};
if any(strcmp(mode,{'resume','report'}))
    list=dir(fullfile(root,'Batch_*','Plan.mat'));
    if strcmp(mode,'report')
        ok=arrayfun(@(x)isfile(fullfile(x.folder,'Finished.mat')),list);
        list=list(ok);
    end
    assert(~isempty(list),'No matching batch. Start with Test04_RL_Auto(''all'').');
    folders=sort({list.folder}); batch=folders{end};
    plan=load(fullfile(batch,'Plan.mat'),'whichModes'); whichModes=plan.whichModes;
    assert(strcmp(fileread(srcM),fileread(fullfile(batch,'Test04_RL_Auto.m'))), ...
        'Runner changed. Start a new batch with Test04_RL_Auto(''all'').');
else
    if strcmp(mode,'all'), whichModes=1:3; else, whichModes=find(strcmp(mode,modes)); end
    src=fullfile(here,'templates');
    for m=whichModes
        assert(isfile(fullfile(src,files{m})),'Missing local template: %s',files{m});
    end
    batch=fullfile(root,['Batch_' stampNow()]);
    assert(~isfolder(batch),'Batch name collision. Retry in a second.');
    mkdir(batch); mkdir(fullfile(batch,'templates'));
    copyfile(srcM,fullfile(batch,'Test04_RL_Auto.m'));
    for m=whichModes
        copyfile(fullfile(src,files{m}),fullfile(batch,'templates',files{m}));
    end
    save(fullfile(batch,'Plan.mat'),'whichModes');
end
templates=fullfile(batch,'templates');
done=0; total=numel(whichModes); runs=cell(1,3);
try
    for m=whichModes
        item=fullfile(batch,modes{m});
        if ~isfolder(item), mkdir(item); end
        marker=fullfile(item,'Validated.mat');
        fprintf('\nTEST 04 | %d/%d | %s\n',done+1,total,upper(modes{m}));
        if isfile(marker)
            prev=load(marker,'sub'); dirRun=fullfile(item,prev.sub);
        else
            assert(~strcmp(mode,'report'),'Missing validated capture: %s',modes{m});
            if m>1 && done>0, pause(2); end
            dirRun=oneRun(modes{m},templates,item);
            [~,sub]=fileparts(dirRun);
            save(marker,'sub');
        end
        run=load(fullfile(dirRun,'Analysis.mat'),'cfg','result','samples','summary');
        assert(strcmp(run.cfg.mode,modes{m}) && run.cfg.N==1001 && run.cfg.Ts==1e-4 && ...
            run.cfg.R==10 && run.cfg.L==0.01 && run.cfg.Vin==1 && height(run.samples)==1001,'Capture or mode mismatch.');
        run.folder=dirRun; runs{m}=run; done=done+1;
    end
    [msg,outFile]=makeReport(batch,runs,whichModes,modes);
    assert(isfile(outFile) && isfile([fileparts(outFile) '.zip']),'Incomplete report.');
    save(fullfile(batch,'Finished.mat'),'whichModes');
    drawnow; clc;
    fprintf('%s\nSaved: %s\nReport ZIP: %s.zip\n',msg,outFile,fileparts(outFile));
catch ME
    file=fullfile(batch,['Error_' stampNow() '.txt']);
    writeText(file,getReport(ME,'extended','hyperlinks','off'));
    clc;
    fprintf(2,'TEST 04 | %d/%d captures loaded | %s\n',done,total,file);
    fprintf(2,'Resume latest batch: Test04_RL_Auto(''resume'')\n');
    rethrow(ME)
end
end

function stamp=stampNow()
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
end

function dirRun=oneRun(mode,templates,root)
switch mode
    case 'offline', suffix=''; N=1001;
    case 'rt', suffix='_RT'; N=1001;
    case 'jitter', suffix='_RT_Jitter'; N=1001;
end
isRT=~strcmp(mode,'offline'); withTS=strcmp(mode,'jitter');
src=fullfile(templates,['T04_Base' suffix '.slx']);
assert(isfile(src),'Missing template: %s',src);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
dirRun=fullfile(root,stamp(10:end));
assert(~isfolder(dirRun),'This run folder already exists. Retry in a second.');
mkdir(dirRun);
fprintf('\n=== TEST 04 | RL | %s ===\n%s\n',upper(mode),dirRun);
prev=pwd; restore=onCleanup(@()cd(prev));
cd(dirRun);
mdl=['RL04' suffix '_' stamp(10:end)];
assert(~bdIsLoaded(mdl),'Generated model name is already in use.');
dest=fullfile(dirRun,[mdl '.slx']);
stage='create RL model copy';
try
    copyfile(src,dest);
    load_system(dest);
    release=onCleanup(@()closeOwnModel(mdl));
    if isRT
        % Resolve the library folder on this installation, never on the author's PC.
        lib=fullfile(matlabroot,'toolbox','sldrt','lib',computer('arch'));
        assert(isfolder(lib),'Desktop Real-Time libraries unavailable. Try offline mode.');
        if ~strcmp(get_param(mdl,'TargetPreCompLibLocation'),lib)
            set_param(mdl,'TargetPreCompLibLocation',lib);
        end
    end
    cfg=struct('Ts',1e-4,'R',10,'L',0.010,'Vin',1,'N',N,'mode',mode);
    cfg.tau=cfg.L/cfg.R;
    % Classical RK4 recurrence for a held voltage and zero initial current.
    x=cfg.Ts/cfg.tau;
    cfg.A=1-x+x^2/2-x^3/6+x^4/24;
    cfg.B=(1-cfg.A)/cfg.R;
    assert(abs(cfg.A-0.9048375)<1e-14 && abs(cfg.B-0.00951625)<1e-14, ...
        'Check RL model coefficients.');
    stage='configure RL step response';
    set_param(mdl,'StopTime','0.1','StartTime','0', ...
        'SolverType','Fixed-step','Solver','FixedStepDiscrete','FixedStep','1e-4');
    step=[mdl '/Step'];
    set_param(step,'Time','0','SampleTime','1e-4');
    pars=get_param(step,'DialogParameters');
    if isfield(pars,'Before')
        set_param(step,'Before','0','After','1');
    elseif isfield(pars,'InitialValue')
        set_param(step,'InitialValue','0','FinalValue','1');
    end
    block=[mdl '/Discrete State-Space'];
    set_param(block,'A',num2str(cfg.A,15),'B',num2str(cfg.B,15),'C','1','D','0','SampleTime','1e-4');
    pars=get_param(block,'DialogParameters');
    if isfield(pars,'X0')
        set_param(block,'X0','0');
    elseif isfield(pars,'InitialCondition')
        set_param(block,'InitialCondition','0');
    end
    stage='configure scope logging';
    % Use unique workspace names. An old scope value cannot be a new capture.
    names={['RL04_I_' stamp],['RL04_E_' stamp],['RL04_T_' stamp]};
    names=names(1:1+double(isRT)+double(withTS));
    scopes={'Scope','Scope1','Scope2'};
    for k=1:numel(names)
        assert(~present(names{k}),'Workspace name collision: %s',names{k});
        sc=get_param([mdl '/' scopes{k}],'ScopeConfiguration');
        sc.DataLogging=true;
        if isprop(sc,'DataLoggingLimitDataPoints'), sc.DataLoggingLimitDataPoints=false; end
        sc.DataLoggingVariableName=names{k};
        assert(strcmp(sc.DataLoggingVariableName,names{k}),'Scope name did not change.');
    end
    if isRT
        assert(strcmpi(get_param(mdl,'SystemTargetFile'),'sldrt.tlc'), ...
            'Expected the Test04 Desktop Real-Time kernel configuration.');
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
    fprintf('RL ready | 1 ms time constant | 100 us | %d samples expected\n',N);
    if ~isRT
        stage='offline simulation';
        simOut=sim(mdl,'ReturnWorkspaceOutputs','on');
        raw=struct('RLData',simOut.get(names{1}));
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
        raw=struct; keys={'RLData','ExecTime','TimestampData'};
        for k=1:numel(names)
            if present(names{k}), raw.(keys{k})=evalin('base',names{k}); end
        end
        if numel(fieldnames(raw))~=numel(names) || ...
                ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
            save('Partial.mat','raw','cfg','names');
            error('RL04:Capture','State %s. Received %d of %d logs. See Partial.mat.', ...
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
    info=sprintf('TEST 04 | %s | %s\n%s\n%s\n',mode,stage,dirRun, ...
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
        error('RL04:Busy','Another kernel job or timer is active. It was left untouched. Run rtwho.');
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
    warning('RL04:Stop','%s',ME.message);
end
try
    if strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','disconnect');
        drawnow;
    end
    close_system(mdl,0);
catch ME
    warning('RL04:Close','%s',ME.message);
end
end

function [z,data,msg]=analyze(raw,c)
n=c.N; y=readLog(raw.RLData,c); t=(0:n-1)'*c.Ts;
ref=(c.Vin/c.R)*(1-exp(-t/c.tau)); err=y-ref;
% Independently check the discrete recurrence and the initial state.
disc=(c.Vin/c.R)*(1-c.A.^(0:n-1)');
z.discretePeak=max(abs(y-disc));
assert(z.discretePeak<1e-10,'Unexpected RL recurrence or logging alignment. Inspect Raw.mat.');
ix=1:101; k=1+round(c.tau/c.Ts);
z.mode=c.mode; z.N=n; z.rmse=sqrt(mean(err.^2));
z.rmse10=sqrt(mean(err(ix).^2)); z.rel=100*norm(err)/norm(ref);
[z.maxErr,pk]=max(abs(err)); z.atPeak_ms=1e3*t(pk);
z.atTau=y(k); z.final=y(end); z.at10=y(ix(end));
data=table(t,y,ref,err,disc,'VariableNames', ...
    {'ModelTime_s','Current_A','Reference_A','Error_A','DiscreteCheck_A'});
msg=sprintf('%-10s %.9f  %.9f  %.9f  %.3e  %.3e  %.3e  %5.2f\n', ...
    c.mode,z.atTau,z.at10,z.final,z.rmse10,z.rmse,z.maxErr,z.atPeak_ms);
msg=[msg sprintf(['RL current | R=10 ohm, L=10 mH | zero initial current | unit step at 0 s\n' ...
    'Current error = sample - analytical at nominal model times.\n' ...
    'Reference IL at 1 / 10 ms: %.12f / %.12f A\n' ...
    'Relative RMS error (0-100 ms): %.9e %% | max discrepancy vs RK4 recurrence %.3e A\n'], ...
    ref(k),ref(ix(end)),z.rel,z.discretePeak)];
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
    'Expected %d points at 100 us, received %d. Check Raw.mat.',c.N,numel(v));
end

function q=rankPct(x)
x=sort(x(:));
q=x(ceil(numel(x)*[0.95 0.99 0.999]));
end

function [msg,outFile]=makeReport(batch,R,whichModes,modes)
target=fullfile(batch,['Report_' stampNow()]); mkdir(target);
msg=sprintf(['===== TEST 04 | RL CURRENT | 100 us | 1001 samples/run =====\n' ...
    '1 V step | R 10 ohm | L 10 mH | tau 1 ms | zero initial current | RK4 recurrence\n' ...
    'Analytical IL at 1 ms %.9f A | at 10 ms %.9f A\n' ...
    'Current and errors in A at nominal model times | RMSE10 first 101 samples | RMSE100 all 1001\n' ...
    'Mode         I(1ms)      I(10ms)     I(100ms)     RMSE10     RMSE100    Max|err|  tPeak(ms)\n'], ...
    0.1*(1-exp(-1)),0.1*(1-exp(-10)));
detail='';
for m=whichModes
    entry=R{m}; prefix=[modes{m} '_'];
    detail=[detail upper(modes{m}) newline entry.summary newline]; %#ok<AGROW>
    msg=[msg strtok(entry.summary,newline) newline]; %#ok<AGROW>
    for name={'Raw.mat','Samples.csv','Summary.txt'}
        copyfile(fullfile(entry.folder,name{1}),fullfile(target,[prefix name{1}]));
    end
    makeFigure(entry.samples,entry.cfg,fullfile(target,[prefix 'Plot.png']));
end
if isequal(whichModes,1:3)
    y1=R{1}.samples.Current_A; y2=R{2}.samples.Current_A; y3=R{3}.samples.Current_A;
    msg=[msg sprintf(['Max |IL difference| (A) Offline vs RT %.3e | RT vs Timestamp %.3e' ...
        ' | Offline vs Timestamp %.3e\n'],max(abs(y1-y2)),max(abs(y2-y3)),max(abs(y1-y3)))];
end
for m=whichModes
    if m==1, continue; end
    z=R{m}.result;
    msg=[msg sprintf('Execution (us) %-7s | mean %.6f | P99 %.6f | peak %.6f | >100 us %d\n', ...
        modes{m},z.eMean,z.e99,z.eMax,z.over)]; %#ok<AGROW>
end
if any(whichModes==3)
    z=R{3}.result;
    msg=[msg sprintf(['Timestamp | 1000 intervals | span %.9f s | observed rate %.4f Hz\n' ...
        'Interval min / mean / max (us) %.6f / %.6f / %.6f\n' ...
        'Jitter (us) | bias %+.6f | RMS %.6f | P99 abs %.6f | max abs %.6f\n' ...
        'Accumulated deviation %+.6f us | abs jitter >5 us %d | >100 us %d\n' ...
        'Non-increasing timestamps %d | separate captures, no deadline verdict.\n'], ...
        z.span,z.rate,z.dtMin,z.meanInterval,z.dtMax,z.bias,z.jRms,z.j99,z.jMax, ...
        z.drift,z.j5,z.j100,z.noninc)];
    if z.noninc>0
        msg=[msg sprintf('WARNING: non-increasing timestamps. Timing capture invalid.\n')];
    elseif abs(z.meanInterval-100)>1
        msg=[msg sprintf('CHECK RATE: observed mean interval differs by over 1 percent.\n')];
    end
else
    msg=[msg sprintf('Actual interval and jitter require the Timestamp run.\n')];
end
outFile=fullfile(target,'CopyMe.txt');
writeText(outFile,msg);
writeText(fullfile(target,'Details.txt'),[msg newline detail]);
files=dir(target); files=files(~[files.isdir]);
zip([target '.zip'],{files.name},target);
end

function makeFigure(T,c,dest)
f=figure('Name',['Test 04 | RL | ' upper(c.mode)],'NumberTitle','off', ...
    'Color','w','Position',[60 75 1060 665]);
if strcmp(c.mode,'offline'), tiledlayout(2,1); else, tiledlayout(2,2); end
navy=[0.08 0.24 0.36]; orange=[0.78 0.30 0.07]; teal=[0 0.47 0.43];
ms=T.ModelTime_s*1e3;
ix=1:101; tf=linspace(0,0.01,1001);
nexttile;
plot(tf*1e3,1e3*(c.Vin/c.R)*(1-exp(-tf/c.tau)),'Color',navy,'LineWidth',1.8); hold on;
plot(ms(ix),1e3*T.Current_A(ix),'o','Color',orange,'MarkerSize',3);
xlabel('Model time (ms)'); ylabel('Inductor current (mA)'); title('RL current | first 10 ms');
xlim([0 10]); ylim([0 108]); grid on;
legend('Analytical','Simulink','Location','southeast');
nexttile;
plot(ms(ix),T.Error_A(ix)*1e9,'Color',teal,'LineWidth',1.5); grid on; xlim([0 10]);
xlabel('Model time (ms)'); ylabel('Error (nA)'); title('Sample minus reference | first 10 ms');
if ~strcmp(c.mode,'offline')
    nexttile; e=T.PreviousExecution_us(2:end);
    plot(ms(2:end),e,'Color',navy); hold on; yline(mean(e),'--','Mean');
    grid on; xlabel('Report time in model (ms)'); ylabel('Execution (\mus)');
    title('Execution time | 1,000 steps'); xlim([0 100]);
    nexttile;
    if strcmp(c.mode,'jitter')
        plot(T.Jitter_us(2:end),'Color',teal); hold on; yline(0,'--');
        xlabel('Interval'); ylabel('Interval error (\mus)'); title('Timestamp jitter vs 100 \mus');
    else
        histogram(e,35,'FaceColor',teal); xlabel('Execution (\mus)'); ylabel('Steps');
        title('Execution time distribution');
    end
    grid on
end
drawnow; exportgraphics(f,dest,'Resolution',160);
end

function writeText(file,msg)
fid=fopen(file,'wt');
assert(fid>=0,'Cannot write %s',file);
cleanup=onCleanup(@()fclose(fid));
fprintf(fid,'%s',msg);
end
