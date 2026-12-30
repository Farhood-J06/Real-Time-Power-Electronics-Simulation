% Public edition by Farhood Jahanian and Alborz Seifaei. Default mode is offline.
function outFile=Test08_BuckBoost_Auto(mode)
% Test 08 | Inverting buck-boost | 100 us | simulated plant only.
% Test08_BuckBoost_Auto('all') runs offline, RT and jitter in one fresh batch.
% Use 'offline', 'rt' or 'jitter' for a single mode. See README.txt.
% 'resume' continues the latest plan. 'report' reads a completed batch.
clc;
if nargin==0, mode='offline'; end
mode=validatestring(mode,{'all','offline','rt','jitter','resume','report'});
srcM=[mfilename('fullpath') '.m'];
here=fileparts(srcM);
root=fullfile(here,'results');
modes={'offline','rt','jitter'};
files={'T08_Base.slx','T08_Base_RT.slx','T08_Base_RT_Jitter.slx'};
if any(strcmp(mode,{'resume','report'}))
    list=dir(fullfile(root,'Batch_*','Plan.mat'));
    if strcmp(mode,'report')
        ok=arrayfun(@(x)isfile(fullfile(x.folder,'Finished.mat')),list);
        list=list(ok);
    end
    assert(~isempty(list),'No matching batch. Start with Test08_BuckBoost_Auto(''all'').');
    folders=sort({list.folder}); batch=folders{end};
    plan=load(fullfile(batch,'Plan.mat'),'whichModes'); whichModes=plan.whichModes;
    assert(strcmp(fileread(srcM),fileread(fullfile(batch,'Test08_BuckBoost_Auto.m'))), ...
        'Runner changed. Start a new batch with Test08_BuckBoost_Auto(''all'').');
else
    if strcmp(mode,'all'), whichModes=1:3; else, whichModes=find(strcmp(mode,modes)); end
    src=fullfile(here,'templates');
    for m=whichModes
        assert(isfile(fullfile(src,files{m})),'Missing local template: %s',files{m});
    end
    batch=fullfile(root,['Batch_' stampNow()]);
    assert(~isfolder(batch),'Batch name collision. Retry in a second.');
    mkdir(batch); mkdir(fullfile(batch,'templates'));
    copyfile(srcM,fullfile(batch,'Test08_BuckBoost_Auto.m'));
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
        fprintf('\nTEST 08 | %d/%d | %s\n',done+1,total,upper(modes{m}));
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
            height(run.samples)==1001,'Capture or mode mismatch.');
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
    fprintf(2,'TEST 08 | %d/%d captures loaded | %s\n',done,total,file);
    fprintf(2,'Resume latest batch: Test08_BuckBoost_Auto(''resume'')\n');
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
src=fullfile(templates,['T08_Base' suffix '.slx']);
assert(isfile(src),'Missing template: %s',src);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
dirRun=fullfile(root,stamp(10:end));
assert(~isfolder(dirRun),'This run folder already exists. Retry in a second.');
mkdir(dirRun);
fprintf('\n=== TEST 08 | Inverting Buck-Boost | %s ===\n%s\n',upper(mode),dirRun);
prev=pwd; restore=onCleanup(@()cd(prev));
cd(dirRun);
mdl=['BB08' suffix '_' stamp(10:end)];
assert(~bdIsLoaded(mdl),'Generated model name is already in use.');
dest=fullfile(dirRun,[mdl '.slx']);
stage='create inverting buck-boost copy';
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
    cfg=struct('R',20,'L',0.020,'C',220e-6,'Vin',12,'Ts',1e-4,...
        'N',N,'mode',mode,'period',20,'on',10);
    % Ideal synchronous inverting buck-boost, x=[signed Vout;iL], augmented by 1.
    % ON: inductor charges from input, capacitor feeds the load alone.
    % OFF: input disconnected. The inductor supplies the negative output.
    % ON: dVo=-Vo/(RC), di=Vin/L. OFF: dVo=-Vo/(RC)-i/C, di=Vo/L.
    decay=1/(cfg.R*cfg.C);
    Fon=[-decay 0 0;0 0 cfg.Vin/cfg.L;0 0 0];
    Foff=[-decay -1/cfg.C 0;1/cfg.L 0 0;0 0 0];
    cfg.onMap=rkMap(cfg.Ts*Fon);
    cfg.offMap=rkMap(cfg.Ts*Foff);
    cycle=cfg.offMap(:,1:2)^(cfg.period-cfg.on)*cfg.onMap(:,1:2)^cfg.on;
    assert(max(abs(eig(cycle)))<1,'Unstable PWM cycle.');
    stage='configure switched inverting buck-boost model';
    set_param(mdl,'StopTime','0.1','StartTime','0',...
        'SolverType','Fixed-step','Solver','FixedStepDiscrete','FixedStep','1e-4');
    load_system('simulink');
    ports=get_param([mdl '/Discrete State-Space'],'PortHandles');
    delete_line(get_param(ports.Outport(1),'Line'));
    delete_line(mdl,'Step/1','Discrete State-Space/1');
    delete_block([mdl '/Step']);
    delete_block([mdl '/Discrete State-Space']);
    pwm=[mdl '/PWM'];
    add_block('simulink/Sources/Pulse Generator',pwm,'Position',[165 140 225 180]);
    set_param(pwm,'PulseType','Sample based');
    set_param(pwm,'Amplitude','1','Period',num2str(cfg.period),...
        'PulseWidth',num2str(cfg.on),'PhaseDelay','0','SampleTime','1e-4');
    add_block('simulink/Sources/Constant',[mdl '/One'],'Value','1',...
        'SampleTime','1e-4','Position',[25 185 55 215]);
    add_block('simulink/Signal Routing/Mux',[mdl '/Augment'],...
        'Inputs','2','Position',[85 90 90 230]);
    add_block('simulink/Math Operations/Gain',[mdl '/ON map'],...
        'Multiplication','Matrix(K*u) (u vector)','Gain',mat2str(cfg.onMap,17),...
        'Position',[175 55 255 105]);
    add_block('simulink/Math Operations/Gain',[mdl '/OFF map'],...
        'Multiplication','Matrix(K*u) (u vector)','Gain',mat2str(cfg.offMap,17),...
        'Position',[175 215 255 265]);
    add_block('simulink/Signal Routing/Switch',[mdl '/Select'],...
        'Criteria','u2 >= Threshold','Threshold','0.5','Position',[335 120 380 200]);
    add_block('simulink/Discrete/Unit Delay',[mdl '/State'],...
        'InitialCondition','[0 0]','SampleTime','1e-4','Position',[440 140 490 180]);
    add_block('simulink/Signal Routing/Mux',[mdl '/Capture'],...
        'Inputs','2','Position',[590 142 595 212]);
    set_param([mdl '/Scope'],'Position',[670 161 700 193]);
    if isRT
        set_param([mdl '/Execution Time'],'Position',[60 360 205 424]);
        set_param([mdl '/Scope1'],'Position',[290 376 320 408]);
    end
    wires={'One/1','Augment/2';'Augment/1','ON map/1';'Augment/1','OFF map/1';...
        'ON map/1','Select/1';'PWM/1','Select/2';'OFF map/1','Select/3';...
        'Select/1','State/1';'State/1','Capture/1';'State/1','Augment/1';...
        'PWM/1','Capture/2';'Capture/1','Scope/1'};
    if withTS
        set_param([mdl '/Timestamp'],'Position',[605 285 750 345]);
        set_param([mdl '/Scope2'],'Position',[805 299 835 331]);
        add_block('simulink/Signal Routing/Demux',[mdl '/Split'],...
            'Outputs','2','Position',[545 300 550 358]);
        add_block('simulink/Sinks/Terminator',[mdl '/UnusedI'],'Position',[605 361 625 379]);
        wires=[wires;{'State/1','Split/1';'Split/1','Timestamp/1';'Split/2','UnusedI/1'}];
    end
    for w=1:size(wires,1)
        add_line(mdl,wires{w,1},wires{w,2},'autorouting','on');
    end
    stage='configure scope logging';
    % Use unique workspace names. An old scope value cannot be a new capture.
    names={['BB08_V_' stamp],['BB08_E_' stamp],['BB08_T_' stamp]};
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
    fprintf('Inverting Buck-Boost ready | RK4, 500 Hz PWM, voltage and current | %.0f us | %d samples expected\n', ...
        cfg.Ts*1e6,N);
    if ~isRT
        stage='offline simulation';
        simOut=sim(mdl,'ReturnWorkspaceOutputs','on');
        raw=struct('BuckBoostData',simOut.get(names{1}));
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
        raw=struct; keys={'BuckBoostData','ExecTime','TimestampData'};
        for k=1:numel(names)
            if present(names{k}), raw.(keys{k})=evalin('base',names{k}); end
        end
        if numel(fieldnames(raw))~=numel(names) || ...
                ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
            save('Partial.mat','raw','cfg','names');
            error('BB08:Capture','State %s. Received %d of %d logs. See Partial.mat.', ...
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
    stage='plot and export';
    makeFigure(samples,cfg,dirRun);
    save('Complete.mat','result','cfg','summary');
    fprintf('DONE | %s\n',dirRun);
catch ME
    info=sprintf('TEST 08 | %s | %s\n%s\n%s\n',mode,stage,dirRun, ...
        getReport(ME,'extended','hyperlinks','off'));
    writeText('Error.txt',info);
    fprintf(2,'Failed at %s. Details: %s\n',stage,fullfile(dirRun,'Error.txt'));
    rethrow(ME)
end
end

function K=rkMap(Z)
P=eye(3)+Z+Z^2/2+Z^3/6+Z^4/24;
K=P(1:2,:);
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
        error('BB08:Busy','Another kernel job or timer is active. It was left untouched. Run rtwho.');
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
    warning('BB08:Stop','%s',ME.message);
end
try
    if strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','disconnect');
        drawnow;
    end
    close_system(mdl,0);
catch ME
    warning('BB08:Close','%s',ME.message);
end
end

function [z,data,msg]=analyze(raw,c)
n=c.N; t=double(raw.BuckBoostData.time(:));
assert(numel(t)==n && all(isfinite(t)) && max(abs(t-(0:n-1)'*c.Ts))<1e-10,...
    'Invalid plant time grid. Expected 1001 samples at 100 us.');
sig=raw.BuckBoostData.signals;
Y=[];
for m=1:numel(sig)
    part=squeeze(double(sig(m).values));
    if size(part,1)~=n && size(part,2)==n, part=part.'; end
    assert(size(part,1)==n,'Unexpected Scope dimensions. Check Raw.mat.');
    Y=[Y part]; %#ok<AGROW>
end
assert(isequal(size(Y),[n 3]) && isreal(Y) && all(isfinite(Y(:))),...
    'Expected a finite N-by-3 Scope signal [Vout iL PWM].');
vc=Y(:,1); il=Y(:,2); gate=Y(:,3);
expected=double(mod((0:n-1)',c.period)<c.on);
assert(isequal(gate,expected),'PWM waveform mismatch. See Raw.mat.');
% Exact propagation under constant command within each nominal sample.
% Reference uses [iL; -Vout]. ON is a linear ramp and RC discharge.
% OFF has no input source and is solved by a matrix exponential.
onDecay=exp(-c.Ts/(c.R*c.C));
Hoff=expm(c.Ts*[0 -1/c.L;1/c.C -1/(c.R*c.C)]);
ref=zeros(2,n);
for k=1:n-1
    if expected(k)==1
        ref(:,k+1)=[ref(1,k)+c.Ts*c.Vin/c.L;ref(2,k)*onDecay];
    else
        ref(:,k+1)=Hoff*ref(:,k);
    end
end
vr=-ref(2,:).'; ir=ref(1,:).';
err=vc-vr; ie=il-ir;
z.mode=c.mode; z.N=n; z.voltage=vc; z.current=il; z.ts=c.Ts;
z.rmse=sqrt(mean(err.^2)); z.irmse=sqrt(mean(ie.^2));
z.peak=max(abs(err)); z.ipeak=max(abs(ie));
% Last ten complete PWM cycles [80,100) ms. Do not double-count the endpoint.
ix=(n-10*c.period):(n-1);
z.vdc=mean(vc(ix)); z.idc=mean(il(ix));
z.vpp=max(vc(ix))-min(vc(ix)); z.ipp=max(il(ix))-min(il(ix));
z.vref=mean(vr(ix)); z.iref=mean(ir(ix));
% Switch node is the top of the grounded inductor, relative to ground.
data=table(t,gate,c.Vin*gate+(1-gate).*vc,vc,il,vr,ir,err,ie,'VariableNames',...
    {'ModelTime_s','PWM','SwitchNode_V','Vout_V','IL_A','Reference_V',...
    'Reference_A','Error_V','Error_A'});
msg=sprintf(['\n===== TEST 08 | IDEAL SYNCHRONOUS INVERTING BUCK-BOOST | %s =====\n' ...
    '12 V | R 20 ohm | L 20 mH | C 220 uF | zero initial states\n' ...
    'Nominal PWM 500 Hz | duty 50%% | 10 on + 10 off | 100 us model step\n' ...
    'Samples %d | duration %.3f ms | PWM sequence verified\n' ...
    'Last 10 cycles [80,100) ms, model time | sampled ripple\n' ...
    'Mean Vout %.9f V | switched reference %.6f V | peak-to-peak %.9f V\n' ...
    'Mean IL %.9f A | switched reference %.6f A | peak-to-peak %.9f A\n' ...
    'Minimum IL in final 10 cycles %.9f A\n' ...
    'Grid reference, exact switched solution at nominal sample times\n' ...
    'Voltage RMSE %.9e V | maximum absolute error %.9e V\n' ...
    'Current RMSE %.9e A | maximum absolute error %.9e A\n'],...
    upper(c.mode),n,t(end)*1e3,z.vdc,z.vref,z.vpp,z.idc,z.iref,...
    z.ipp,min(il(ix)),z.rmse,z.peak,z.irmse,z.ipeak);
assert(z.peak<1e-5 && z.ipeak<1e-6 && abs(z.vdc-z.vref)<1e-5 && ...
    abs(z.idc-z.iref)<1e-6 && min(il(2:end))>0 && max(vc(ix))<0,...
    'Unexpected numeric response. Inspect Raw.mat before continuing.');
if strcmp(c.mode,'offline'),return;end
et=readLog(raw.ExecTime,c)*1e6;
assert(all(et>=0),'Negative execution time in raw file.');
% The initial reading reports no previous execution. Never drop later zeros.
e=et(2:end); budget=c.Ts*1e6;
data.PreviousExecution_us=[NaN;e];
z.eMean=mean(e);z.eMax=max(e);z.load=100*z.eMean/budget;
z.over=sum(e>budget); q=rankPct(e);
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
z.dMin=min(d); z.dMax=max(d); z.jRms=sqrt(mean(j.^2));z.jMax=max(a); z.p99=q(2); z.gt5=sum(a>5); z.gt100=sum(a>100);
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

function makeFigure(T,c,dest)
f=figure('Name',['Test 08 | Inverting Buck-Boost | ' upper(c.mode)],'NumberTitle','off', ...
    'Color','w','Position',[70 90 1050 650]);
if strcmp(c.mode,'offline'), tiledlayout(2,2); else, tiledlayout(3,2); end
navy=[0.08 0.24 0.36]; orange=[0.78 0.30 0.07]; teal=[0 0.47 0.43];
ix=1:601; tail=941:1001; ms=T.ModelTime_s*1e3;
nexttile;
plot(ms(ix),T.Reference_V(ix),'Color',navy,'LineWidth',1.6);hold on;
plot(ms(ix),T.Vout_V(ix),'o','Color',orange,'MarkerSize',2.6);
xlabel('Model time (ms)');ylabel('Vout (V)');title('Start-up | signed output voltage');
grid on;legend('Exact on grid','Simulink','Location','northeast');
nexttile;
plot(ms(ix),T.Reference_A(ix),'Color',navy,'LineWidth',1.6);hold on;
plot(ms(ix),T.IL_A(ix),'o','Color',teal,'MarkerSize',2.6);
xlabel('Model time (ms)');ylabel('Inductor current (A)');title('Start-up | current');grid on;
nexttile;
stairs(ms(tail),T.SwitchNode_V(tail),'Color',navy,'LineWidth',1.2);
ylim([-16 15]);xlim([94 100]);grid on;title('Switch node | final 3 periods');
xlabel('Model time (ms)');ylabel('Voltage (V)');
nexttile;
yyaxis left;plot(ms(tail),T.Vout_V(tail),'.-');ylabel('Vout (V)');
yyaxis right;plot(ms(tail),T.IL_A(tail),'.-');ylabel('Inductor current (A)');
grid on;xlim([94 100]);title('Sampled ripple | final 3 periods');xlabel('Model time (ms)');
if ~strcmp(c.mode,'offline')
    nexttile; e=T.PreviousExecution_us(2:end);
    plot(ms(2:end),e,'Color',navy);hold on;yline(mean(e),'--','Mean');
    grid on; xlabel('Report time in model (ms)');ylabel('Execution (\mus)');
    title('Execution time | 1,000 steps');
    nexttile;
    if strcmp(c.mode,'jitter')
        plot(T.Jitter_us(2:end),'Color',teal);hold on;yline(0,'--');
        xlabel('Interval');ylabel('Interval error (\mus)');title('Timestamp jitter vs 100 \mus');
    else
        histogram(e,35,'FaceColor',teal);xlabel('Execution (\mus)');ylabel('Steps');
        title('Execution time distribution');
    end
    grid on
end
drawnow;
exportgraphics(f,fullfile(dest,'Plot.png'),'Resolution',160);
end

function [msg,outFile]=makeReport(batch,R,whichModes,modes)
target=fullfile(batch,['Report_' stampNow()]); mkdir(target);
detail=''; v=cell(1,3);
for m=whichModes
    entry=R{m}; prefix=[modes{m} '_']; v{m}=entry.result;
    detail=[detail upper(modes{m}) newline entry.summary newline]; %#ok<AGROW>
    for name={'Raw.mat','Samples.csv','Plot.png','Summary.txt'}
        copyfile(fullfile(entry.folder,name{1}),fullfile(target,[prefix name{1}]));
    end
    models=dir(fullfile(entry.folder,'*.slx'));
    if isscalar(models)
        copyfile(fullfile(entry.folder,models(1).name),target);
    end
end
if isequal(whichModes,1:3)
    a=v{1};b=v{2};j=v{3};
    msg=sprintf(['\n===== TEST 08 | INVERTING BUCK-BOOST | 100 us | 1001 samples per run =====\n' ...
        '12 V | 20 ohm | 20 mH | 220 uF | 500 Hz PWM | 50%% duty\n' ...
        'Negative output polarity is expected. Reference uses nominal model time.\n' ...
        'Last 10 cycles | switched reference %.6f V, %.6f A inductor current\n' ...
        'Mode                  Offline         RT      Timestamp\n' ...
        'Vout mean (V)       %9.6f  %9.6f  %9.6f\n' ...
        'IL mean (A)         %9.6f  %9.6f  %9.6f\n' ...
        'Vout ripple (V pp)  %9.6f  %9.6f  %9.6f\n' ...
        'IL ripple (A pp)    %9.6f  %9.6f  %9.6f\n' ...
        'RMSE Vout (V)       %9.3e  %9.3e  %9.3e\n' ...
        'RMSE IL (A)         %9.3e  %9.3e  %9.3e\n' ...
        'Max |V difference| offline vs RT %.3e V | RT vs timestamp %.3e V\n' ...
        'Max |I difference| offline vs RT %.3e A | RT vs timestamp %.3e A\n' ...
        'Execution mean (us) | RT %.6f | timestamp %.6f\n' ...
        'Execution peak (us) | RT %.6f | timestamp %.6f\n' ...
        'Execution > 100 us | RT %d | timestamp %d\n' ...
        'Interval min / max (us) %.6f / %.6f\n' ...
        'Interval mean %.6f us | RMS jitter %.6f us | max abs jitter %.6f us\n' ...
        'P99 abs jitter %.6f us | abs jitter > 5 us %d | > 100 us %d\n' ...
        'Non-increasing timestamps %d | separate runs, no deadline verdict.\n'], ...
        a.vref,a.iref,a.vdc,b.vdc,j.vdc,a.idc,b.idc,j.idc,a.vpp,b.vpp,j.vpp,a.ipp,b.ipp,j.ipp,...
        a.rmse,b.rmse,j.rmse,a.irmse,b.irmse,j.irmse,...
        max(abs(a.voltage-b.voltage)),max(abs(b.voltage-j.voltage)),...
        max(abs(a.current-b.current)),max(abs(b.current-j.current)),...
        b.eMean,j.eMean,b.eMax,j.eMax,b.over,j.over,j.dMin,j.dMax,j.meanInterval,j.jRms,...
        j.jMax,j.p99,j.gt5,j.gt100,j.noninc);
    if j.noninc>0 || abs(j.meanInterval-100)>1
        msg=[msg sprintf('WARNING: rate or timestamp consistency check failed. Review the capture.\n')];
    end
else
    msg=detail;
end
outFile=fullfile(target,'CopyMe.txt');
writeText(outFile,msg);
if numel(whichModes)>1, detail=[msg newline detail]; end
writeText(fullfile(target,'Details.txt'),detail);
copyfile(fullfile(batch,'Test08_BuckBoost_Auto.m'),target);
files=dir(target); files=files(~[files.isdir]);
zip([target '.zip'],{files.name},target);
end

function writeText(file,msg)
fid=fopen(file,'wt');
if fid<0, warning('BB08:Log','Cannot write %s',file); return; end
fprintf(fid,'%s',msg);
fclose(fid);
end
