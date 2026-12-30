% Public edition by Farhood Jahanian and Alborz Seifaei. Default mode is offline.
function outFile=Test10_ThreePhase_Auto(mode)
% Test 10 | Three-phase inverter | 100 us | simulated plant only.
% Test10_ThreePhase_Auto('all') runs offline, RT and jitter in one fresh batch.
% Use 'offline', 'rt' or 'jitter' for a single mode. See README.txt.
% 'resume' continues the latest plan. 'report' reads a completed batch.
clc;
if nargin==0, mode='offline'; end
mode=validatestring(mode,{'all','offline','rt','jitter','resume','report'});
srcM=[mfilename('fullpath') '.m'];
here=fileparts(srcM);
root=fullfile(here,'results');
modes={'offline','rt','jitter'};
files={'T10_Base.slx','T10_Base_RT.slx','T10_Base_RT_Jitter.slx'};
if any(strcmp(mode,{'resume','report'}))
    list=dir(fullfile(root,'Batch_*','Plan.mat'));
    if strcmp(mode,'report')
        ok=arrayfun(@(x)isfile(fullfile(x.folder,'Finished.mat')),list);
        list=list(ok);
    end
    assert(~isempty(list),'No matching batch. Start with Test10_ThreePhase_Auto(''all'').');
    folders=sort({list.folder}); batch=folders{end};
    plan=load(fullfile(batch,'Plan.mat'),'whichModes'); whichModes=plan.whichModes;
    assert(strcmp(fileread(srcM),fileread(fullfile(batch,'Test10_ThreePhase_Auto.m'))), ...
        'Runner changed. Start a new batch with Test10_ThreePhase_Auto(''all'').');
else
    if strcmp(mode,'all'), whichModes=1:3; else, whichModes=find(strcmp(mode,modes)); end
    src=fullfile(here,'templates');
    for m=whichModes
        assert(isfile(fullfile(src,files{m})),'Missing local template: %s',files{m});
    end
    batch=fullfile(root,['Batch_' stampNow()]);
    assert(~isfolder(batch),'Batch name collision. Retry in a second.');
    mkdir(batch); mkdir(fullfile(batch,'templates'));
    copyfile(srcM,fullfile(batch,'Test10_ThreePhase_Auto.m'));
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
        fprintf('\nTEST 10 | %d/%d | %s\n',done+1,total,upper(modes{m}));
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
    fprintf(2,'TEST 10 | %d/%d captures loaded | %s\n',done,total,file);
    fprintf(2,'Resume latest batch: Test10_ThreePhase_Auto(''resume'')\n');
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
src=fullfile(templates,['T10_Base' suffix '.slx']);
assert(isfile(src),'Missing template: %s',src);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
dirRun=fullfile(root,stamp(10:end));
assert(~isfolder(dirRun),'This run folder already exists. Retry in a second.');
mkdir(dirRun);
fprintf('\n=== TEST 10 | Three-phase inverter | %s ===\n%s\n',upper(mode),dirRun);
prev=pwd; restore=onCleanup(@()cd(prev));
cd(dirRun);
mdl=['INV10' suffix '_' stamp(10:end)];
assert(~bdIsLoaded(mdl),'Generated model name is already in use.');
dest=fullfile(dirRun,[mdl '.slx']);
stage='create three-phase inverter copy';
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
    cfg=struct('R',10,'L',0.020,'Vdc',12,'Ts',1e-4,'f0',50,...
        'fc',500,'ma',0.8,'N',N,'mode',mode);
    cfg.Nc=round(1/(cfg.Ts*cfg.fc));
    cfg.N0=round(1/(cfg.Ts*cfg.f0));
    assert(cfg.Nc==20 && cfg.N0==200 && N==1001,'Unexpected test grid.');
    % Isolated star: L*di/dt=Vdc*(I-ones(3)/3)*S-R*i. Hold S for one step.
    z=-cfg.R*cfg.Ts/cfg.L;
    cfg.A=1+z+z^2/2+z^3/6+z^4/24;
    cfg.Vmap=cfg.Vdc*(eye(3)-ones(3)/3);
    cfg.B=(1-cfg.A)/cfg.R*cfg.Vmap;
    assert(abs(cfg.A)<1,'Unstable discrete RL model.');
    stage='configure three legs, modulation and RL load';
    set_param(mdl,'StopTime','0.1','StartTime','0',...
        'SolverType','Fixed-step','Solver','FixedStepDiscrete','FixedStep','1e-4');
    load_system('simulink');
    block=[mdl '/Discrete State-Space'];
    ports=get_param(block,'PortHandles');
    delete_line(get_param(ports.Outport(1),'Line'));
    delete_line(mdl,'Step/1','Discrete State-Space/1');
    delete_block([mdl '/Step']);
    % Triangle: -1,-0.8,...,1,0.8,...,-0.8. No duplicate endpoint.
    k=(0:cfg.Nc-1)';
    tri=1-4*abs(k/cfg.Nc-0.5);
    car=[mdl '/Triangle'];
    add_block(sprintf('simulink/Sources/Repeating\nSequence\nStair'),car,...
        'Position',[25 490 82 530]);
    args=get_param(car,'DialogParameters');
    if isfield(args,'OutValues')
        set_param(car,'OutValues',mat2str(tri,17),'tsamp','1e-4');
    elseif isfield(args,'rep_seq_y')
        set_param(car,'rep_seq_y',mat2str(tri,17),'tsamp','1e-4');
    else
        error('INV10:Carrier','Cannot locate the repeating sequence values parameter.');
    end
    % Three separate sampled modulators share a carrier. The Mux order is ABC.
    abc='ABC'; shift={'0','-2*pi/3','2*pi/3'};
    wires=cell(0,2);
    add_block('simulink/Signal Routing/Mux',[mdl '/Gates'],...
        'Inputs','3','Position',[405 80 410 400]);
    for ph=1:3
        y=85+155*(ph-1);
        ref=['Ref' abc(ph)]; delta=['Delta' abc(ph)];
        hi=['High' abc(ph)]; lo=['Low' abc(ph)]; leg=['Leg' abc(ph)];
        add_block('simulink/Sources/Sine Wave',[mdl '/' ref],...
            'Position',[25 y-24 82 y+16],'SineType','Time based',...
            'Amplitude',num2str(cfg.ma),'Bias','0','Frequency','2*pi*50',...
            'Phase',shift{ph},'SampleTime','1e-4');
        add_block('simulink/Math Operations/Sum',[mdl '/' delta],...
            'Inputs','+-','Position',[144 y-15 172 y+15]);
        add_block('simulink/Sources/Constant',[mdl '/' hi],...
            'Value','1','SampleTime','1e-4','Position',[216 y-59 246 y-35]);
        add_block('simulink/Sources/Constant',[mdl '/' lo],...
            'Value','0','SampleTime','1e-4','Position',[216 y+35 246 y+59]);
        add_block('simulink/Signal Routing/Switch',[mdl '/' leg],...
            'Criteria','u2 >= Threshold','Threshold','0','Position',[307 y-34 347 y+34]);
        wires=[wires;{[ref '/1'],[delta '/1'];'Triangle/1',[delta '/2'];...
            [delta '/1'],[leg '/2'];[hi '/1'],[leg '/1'];[lo '/1'],[leg '/3'];...
            [leg '/1'],['Gates/' num2str(ph)]}]; %#ok<AGROW>
    end
    % Three current states. Output voltages are relative to the floating neutral.
    C=[zeros(3);eye(3);zeros(3)]; D=[cfg.Vmap;zeros(3);eye(3)];
    set_param(block,'Position',[473 206 611 274],'A',mat2str(cfg.A*eye(3),17),...
        'B',mat2str(cfg.B,17),'C',mat2str(C,17),'D',mat2str(D,17),'SampleTime','1e-4');
    params=get_param(block,'DialogParameters');
    if isfield(params,'X0')
        set_param(block,'X0','[0;0;0]');
    else
        set_param(block,'InitialCondition','[0;0;0]');
    end
    set_param([mdl '/Scope'],'Position',[775 224 805 256]);
    wires=[wires;{'Gates/1','Discrete State-Space/1';'Discrete State-Space/1','Scope/1'}];
    if isRT
        set_param([mdl '/Execution Time'],'Position',[290 501 435 565]);
        set_param([mdl '/Scope1'],'Position',[525 517 555 549]);
    end
    if withTS
        set_param([mdl '/Timestamp'],'Position',[746 337 882 397]);
        set_param([mdl '/Scope2'],'Position',[923 351 953 383]);
        add_block('simulink/Signal Routing/Demux',[mdl '/Split'],...
            'Outputs','[1 8]','Position',[680 349 685 419]);
        add_block('simulink/Sinks/Terminator',[mdl '/Unused'],'Position',[746 420 766 440]);
        wires=[wires;{'Discrete State-Space/1','Split/1';'Split/1','Timestamp/1';...
            'Split/2','Unused/1'}];
    end
    for w=1:size(wires,1)
        add_line(mdl,wires{w,1},wires{w,2},'autorouting','on');
    end
    stage='configure scope logging';
    % Use unique workspace names. An old scope value cannot be a new capture.
    names={['INV10_V_' stamp],['INV10_E_' stamp],['INV10_T_' stamp]};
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
    fprintf('Three-phase inverter ready | RK4, 50 Hz three-leg SPWM, 500 Hz carrier | %.0f us | %d samples expected\n', ...
        cfg.Ts*1e6,N);
    if ~isRT
        stage='offline simulation';
        simOut=sim(mdl,'ReturnWorkspaceOutputs','on');
        raw=struct('ThreePhaseData',simOut.get(names{1}));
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
        raw=struct; keys={'ThreePhaseData','ExecTime','TimestampData'};
        for k=1:numel(names)
            if present(names{k}), raw.(keys{k})=evalin('base',names{k}); end
        end
        if numel(fieldnames(raw))~=numel(names) || ...
                ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
            save('Partial.mat','raw','cfg','names');
            error('INV10:Capture','State %s. Received %d of %d logs. See Partial.mat.', ...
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
    info=sprintf('TEST 10 | %s | %s\n%s\n%s\n',mode,stage,dirRun, ...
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
        error('INV10:Busy','Another kernel job or timer is active. It was left untouched. Run rtwho.');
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
    warning('INV10:Stop','%s',ME.message);
end
try
    if strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','disconnect');
        drawnow;
    end
    close_system(mdl,0);
catch ME
    warning('INV10:Close','%s',ME.message);
end
end

function [z,data,msg]=analyze(raw,c)
n=c.N; t=double(raw.ThreePhaseData.time(:));
assert(numel(t)==n && all(isfinite(t)) && max(abs(t-(0:n-1)'*c.Ts))<1e-10,...
    'Invalid plant time grid. Expected 1001 samples at 100 us.');
sig=raw.ThreePhaseData.signals;
Y=[];
for m=1:numel(sig)
    part=squeeze(double(sig(m).values));
    if size(part,1)~=n && size(part,2)==n, part=part.'; end
    assert(size(part,1)==n,'Unexpected Scope dimensions. Check Raw.mat.');
    Y=[Y part]; %#ok<AGROW>
end
assert(isequal(size(Y),[n 9]) && isreal(Y) && all(isfinite(Y(:))),...
    'Expected N-by-9 [VaN VbN VcN Ia Ib Ic Sa Sb Sc].');
v=Y(:,1:3); i=Y(:,4:6); gate=Y(:,7:9);
k=(0:n-1)';
sine=c.ma*sin(2*pi*c.f0*k*c.Ts+[0 -2*pi/3 2*pi/3]);
tri=-1+(4/c.Nc)*min(mod(k,c.Nc),c.Nc-mod(k,c.Nc));
assert(min(abs(sine-tri),[],'all')>1e-7,'Ambiguous comparator edge.');
expected=double(sine>=tri);
% Independent gate check, neutral reconstruction and exact RL response.
pole=c.Vdc*expected; vr=pole-mean(pole,2);
vl=v-v(:,[2 3 1]);
assert(isequal(gate,expected) && max(abs(v-vr),[],'all')<1e-10 && ...
    max(abs(vl-(pole-pole(:,[2 3 1]))),[],'all')<1e-10,...
    'Gate sequence, line voltage or floating neutral mismatch. Inspect Raw.mat.');
p=exp(-c.R*c.Ts/c.L); ir=zeros(n,3);
for h=1:n-1
    ir(h+1,:)=p*ir(h,:)+(1-p)*vr(h,:)/c.R;
end
err=i-ir;
z.mode=c.mode; z.N=n; z.voltage=v; z.current=i; z.ts=c.Ts;
z.irmse=sqrt(mean(err(:).^2)); z.ipeak=max(abs(err(:)));
z.kcl=max(abs(sum(i,2))); z.vsum=max(abs(sum(v,2)));
z.edges=sum(diff(gate,1,1)~=0,1);
% Two complete cycles on the model grid [60,100) ms. RMS phasors.
ix=(n-2*c.N0:n-1)';
ph=exp(-1j*2*pi*k(ix)/c.N0);
fund=@(x)sqrt(2)*mean(x(ix,:).*ph,1);
total=@(x)sqrt(mean(x(ix,:).^2,1));
V=fund(v); I=fund(i); VL=fund(vl);
z.vrms=total(v); z.irms=total(i); z.llrms=total(vl);
z.v1=abs(V); z.i1=abs(I); z.ll1=abs(VL);
z.vdc=mean(v(ix,:),1); z.idc=mean(i(ix,:),1);
z.lag=angle(V.*conj(I))*180/pi;
alpha=exp(2j*pi/3);
seq=[1 1;alpha alpha^2;alpha^2 alpha]/3;
vs=V*seq; iseq=I*seq;
assert(abs(vs(1))>1e-6 && abs(iseq(1))>1e-6,'No ABC positive sequence.');
z.vuf=100*abs(vs(2)/vs(1)); z.iuf=100*abs(iseq(2)/iseq(1));
z.vpos=abs(vs(1)); z.ipos=abs(iseq(1));
assert(z.ipeak<1e-6 && z.kcl<1e-10 && z.vsum<1e-10 && all(z.edges==100),...
    'Electrical checks failed. Review Raw.mat.');
% An exact 120 degree reference shift is not an integer number of time steps.
% Do not assume identical fundamental magnitudes or zero DC after sampled PWM.
data=array2table([t tri sine gate v vl i ir err],...
    'VariableNames',{'ModelTime_s','Carrier','RefA','RefB','RefC','Sa','Sb','Sc',...
    'VaN_V','VbN_V','VcN_V','Vab_V','Vbc_V','Vca_V','Ia_A','Ib_A','Ic_A',...
    'ExactIa_A','ExactIb_A','ExactIc_A','ErrIa_A','ErrIb_A','ErrIc_A'});
msg=sprintf(['\n===== TEST 10 | THREE-PHASE INVERTER | %s =====\n' ...
    '12 V DC | isolated Y | per phase R 10 ohm, L 20 mH | zero initial currents\n' ...
    '50 Hz SPWM | 500 Hz carrier | m 0.8 | 100 us | %d samples | edges %d/%d/%d\n' ...
    'RMS and phasors on [60,100) ms | columns A/B/C or AB/BC/CA\n' ...
    'Phase RMS (V)       %.6f  %.6f  %.6f\n' ...
    'Phase 50 Hz (V)     %.6f  %.6f  %.6f\n' ...
    'Line RMS (V)        %.6f  %.6f  %.6f\n' ...
    'Line 50 Hz (V)      %.6f  %.6f  %.6f\n' ...
    'Current RMS (A)     %.6f  %.6f  %.6f\n' ...
    'Current 50 Hz (A)   %.6f  %.6f  %.6f\n' ...
    'Phase DC (V)        %+.6f  %+.6f  %+.6f\n' ...
    'Current DC (A)      %+.6f  %+.6f  %+.6f\n' ...
    'Sampled lag (deg)   %.4f  %.4f  %.4f\n' ...
    '50 Hz negative/positive sequence | V %.4f %% | I %.4f %%\n' ...
    'Max |Ia+Ib+Ic| %.3e A | Max |VaN+VbN+VcN| %.3e V\n' ...
    'Current error vs exact on grid, all phases and times | RMSE %.9e A | max %.9e A\n'],...
    upper(c.mode),n,z.edges,z.vrms,z.v1,z.llrms,z.ll1,z.irms,z.i1,z.vdc,z.idc,...
    z.lag,z.vuf,z.iuf,z.kcl,z.vsum,z.irmse,z.ipeak);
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
f=figure('Name',['Test 10 | Three-phase inverter | ' upper(c.mode)],'NumberTitle','off', ...
    'Color','w','Position',[70 90 1050 650]);
if strcmp(c.mode,'offline'), tiledlayout(2,2); else, tiledlayout(3,2); end
navy=[0.08 0.24 0.36]; orange=[0.78 0.30 0.07]; teal=[0 0.47 0.43];
ix=601:1001; ms=T.ModelTime_s*1e3;
colors=[navy;orange;teal];
nexttile; colororder(colors);
plot(ms(ix),T{ix,{'RefA','RefB','RefC'}},'LineWidth',1.25); hold on;
stairs(ms(ix),T.Carrier(ix),'Color',[.58 .63 .68]);
title('SPWM | common carrier'); legend('A','B','C','Carrier','Location','eastoutside');
xlabel('Model time (ms)');ylabel('Command');grid on
nexttile;
stairs(ms(ix),T.Vab_V(ix),'Color',navy);hold on
stairs(ms(ix),T.VaN_V(ix),'Color',orange);
title('Line and phase voltages');legend('V_{AB}','V_{AN}','Location','eastoutside');
xlabel('Model time (ms)');ylabel('Voltage (V)');ylim([-14 14]);grid on
nexttile; colororder(colors);
plot(ms(ix),T{ix,{'Ia_A','Ib_A','Ic_A'}},'LineWidth',1.2);
xlabel('Model time (ms)');ylabel('Current (A)');title('Three RL currents | final two cycles');
grid on;legend('A','B','C','Location','eastoutside');
nexttile; colororder(colors);
plot(ms,T{:,{'ErrIa_A','ErrIb_A','ErrIc_A'}}*1e9,'LineWidth',.85);
xlabel('Model time (ms)');ylabel('Current error (nA)');title('RK4 minus exact | all samples');grid on
legend('A','B','C','Location','eastoutside');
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
    delta=@(x,y)max(abs(x(:)-y(:)));
    dv=[delta(a.voltage,b.voltage),delta(b.voltage,j.voltage)];
    di=[delta(a.current,b.current),delta(b.current,j.current)];
    msg=sprintf(['\n===== TEST 10 | THREE-PHASE INVERTER | 100 us | 1001 samples per run =====\n' ...
        '12 V DC | floating Y | 10 ohm + 20 mH per phase | SPWM 50 Hz | carrier 500 Hz | m=0.8\n' ...
        'Gates verified | transitions A/B/C %d/%d/%d | RMS window [60,100) ms\n' ...
        'Offline by phase          A / AB       B / BC       C / CA\n' ...
        'Phase RMS (V)          %10.6f   %10.6f   %10.6f\n' ...
        'Phase 50 Hz RMS (V)    %10.6f   %10.6f   %10.6f\n' ...
        'Line RMS (V)           %10.6f   %10.6f   %10.6f\n' ...
        'Line 50 Hz RMS (V)     %10.6f   %10.6f   %10.6f\n' ...
        'Current RMS (A)        %10.6f   %10.6f   %10.6f\n' ...
        'Current 50 Hz RMS (A)  %10.6f   %10.6f   %10.6f\n' ...
        'Phase DC (V)           %+10.6f   %+10.6f   %+10.6f\n' ...
        'Current DC (A)         %+10.6f   %+10.6f   %+10.6f\n' ...
        '50 Hz I lag (deg)      %10.4f   %10.4f   %10.4f\n' ...
        'Mode                      Offline          RT    Timestamp\n' ...
        'Positive seq V (V)     %10.6f   %10.6f   %10.6f\n' ...
        'Positive seq I (A)     %10.6f   %10.6f   %10.6f\n' ...
        'V neg/pos 50 Hz (%%)    %10.4f   %10.4f   %10.4f\n' ...
        'I neg/pos 50 Hz (%%)    %10.4f   %10.4f   %10.4f\n' ...
        'Max |Ia+Ib+Ic| (A)     %10.3e   %10.3e   %10.3e\n' ...
        'I RMSE vs exact (A)    %10.3e   %10.3e   %10.3e\n' ...
        'Max |I error| (A)      %10.3e   %10.3e   %10.3e\n' ...
        'Max |V difference| offline vs RT %.3e V | RT vs timestamp %.3e V\n' ...
        'Max |I difference| offline vs RT %.3e A | RT vs timestamp %.3e A\n' ...
        'Execution mean (us) | RT %.6f | timestamp %.6f\n' ...
        'Execution peak (us) | RT %.6f | timestamp %.6f\n' ...
        'Execution > 100 us | RT %d | timestamp %d\n' ...
        'Interval min / max (us) %.6f / %.6f\n' ...
        'Interval mean %.6f us | RMS jitter %.6f us | max abs jitter %.6f us\n' ...
        'P99 abs jitter %.6f us | abs jitter > 5 us %d | > 100 us %d\n' ...
        'Non-increasing timestamps %d | separate runs, no deadline verdict.\n'], ...
        a.edges,a.vrms,a.v1,a.llrms,a.ll1,a.irms,a.i1,a.vdc,a.idc,a.lag,...
        a.vpos,b.vpos,j.vpos,a.ipos,b.ipos,j.ipos,a.vuf,b.vuf,j.vuf,a.iuf,b.iuf,j.iuf,...
        a.kcl,b.kcl,j.kcl,a.irmse,b.irmse,j.irmse,a.ipeak,b.ipeak,j.ipeak,dv,di,...
        b.eMean,j.eMean,b.eMax,j.eMax,b.over,j.over,j.dMin,j.dMax,j.meanInterval,j.jRms,...
        j.jMax,j.p99,j.gt5,j.gt100,j.noninc);
    if max(dv)>1e-10 || max(di)>1e-10
        msg=[msg sprintf('WARNING: runs differ. See per-mode values in Details.txt.\n')];
    end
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
copyfile(fullfile(batch,'Test10_ThreePhase_Auto.m'),target);
files=dir(target); files=files(~[files.isdir]);
zip([target '.zip'],{files.name},target);
end

function writeText(file,msg)
fid=fopen(file,'wt');
if fid<0, warning('INV10:Log','Cannot write %s',file); return; end
fprintf(fid,'%s',msg);
fclose(fid);
end
