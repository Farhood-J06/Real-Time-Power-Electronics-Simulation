function folder=run_stability(secondsPerRun,repeats,label)
% Continuous Test 12 captures. Gaps between builds are never timed.
if nargin==0, secondsPerRun='selftest'; end
if nargin<2, repeats=1; end
if nargin<3, label='baseline'; end
if isequal(secondsPerRun,'selftest')
    t=(0:10000)'/1e4; e=ones(10000,1);
    a=metrics(t,e); assert(a.OverBudget==0 && a.MaxAbs_us<1e-6);
    t(5001:end)=t(5001:end)+0.00025; e(10)=110;
    a=metrics(t,e); assert(a.OverBudget==1 && a.GapsGe2T==1 && abs(a.Drift_us-250)<1e-5);
    folder='Synthetic self-test passed'; disp(folder); return
end
validateattributes(secondsPerRun,{'double'},{'scalar','real','finite','integer','>=',1,'<=',600});
validateattributes(repeats,{'double'},{'scalar','integer','>=',1,'<=',100});
assert(ispc && ~isempty(which('rtwho')),'Windows with Simulink Desktop Real-Time required.');
base=fileparts(mfilename('fullpath'));
folder=fullfile(base,'results',char(datetime('now','Format','yyyyMMdd_HHmmss_SSS')));
assert(~isfolder(folder)); mkdir(folder); disp(folder);
environment=ver; cpu=getenv('PROCESSOR_IDENTIFIER');
save(fullfile(folder,'plan.mat'),'environment','cpu','secondsPerRun','repeats','label');
summary=table();
for r=1:repeats
    root=fullfile(folder,sprintf('run_%03d',r)); mkdir(root);
    [d,a]=oneRun('jitter',fullfile(base,'templates'),root,secondsPerRun);
    a.Run=r; a.Label=string(label); a.Directory=string(d(numel(folder)+2:end));
    if r==1, summary=a; else, summary=[summary;a]; end
    writetable(summary,fullfile(folder,'summary.csv')); disp(a);
    if r<repeats, pause(2); end
end
save(fullfile(folder,'finished.mat'),'summary');
end

function a=metrics(t,e)
d=diff(t)*1e6; j=d-100; v=sort(abs(j)); n=numel(d);
assert(all(d>0) && all(isfinite(d)) && numel(e)==n && all(isfinite(e)) && all(e>=0),'Invalid timing log');
a=table(n,t(end)-t(1),1e6/mean(d),mean(d),sum(j),max(abs(cumsum(j))),...
    sqrt(mean(j.^2)),v(ceil(.99*n)),v(ceil(.999*n)),v(end),sum(abs(j)>5),...
    sum(d>=200),mean(e),max(e),sum(e>100),'VariableNames',...
    {'Steps','Span_s','Rate_Hz','MeanPeriod_us','Drift_us','MaxPhaseError_us',...
    'RMS_us','P99Abs_us','P999Abs_us','MaxAbs_us','AbsGt5','GapsGe2T',...
    'MeanCompute_us','MaxCompute_us','OverBudget'});
end

function [dirRun,a]=oneRun(mode,templates,root,secondsPerRun)
switch mode
    case 'offline', suffix=''; N=secondsPerRun*10000+1;
    case 'rt', suffix='_RT'; N=secondsPerRun*10000+1;
    case 'jitter', suffix='_RT_Jitter'; N=secondsPerRun*10000+1;
end
isRT=~strcmp(mode,'offline'); withTS=strcmp(mode,'jitter');
src=fullfile(templates,['T12_Base' suffix '.slx']);
assert(isfile(src),'Missing template: %s',src);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
dirRun=fullfile(root,stamp(10:end));
assert(~isfolder(dirRun),'This run folder already exists. Retry in a second.');
mkdir(dirRun);
fprintf('\n=== TEST 12 | Predictive DPC | %s ===\n%s\n',upper(mode),dirRun);
prev=pwd; restore=onCleanup(@()cd(prev));
cd(dirRun);
mdl=['DPC12' suffix '_' stamp(10:end)];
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
        'Vphase',3,'N',N,'mode',mode);
    stage='configure discrete closed-loop simulation';
    set_param(mdl,'StopTime',num2str(secondsPerRun),'StartTime','0',...
        'SolverType','Fixed-step','Solver','FixedStepDiscrete','FixedStep','1e-4');
    load_system('simulink');
    block=[mdl '/Discrete State-Space'];
    ports=get_param(block,'PortHandles');
    delete_line(get_param(ports.Outport(1),'Line'));
    delete_line(mdl,'Step/1','Discrete State-Space/1');
    delete_block([mdl '/Step']);
    % Continuous augmented dynamics [i_ab, inverter_ab, grid_ab].
    % Hold inverter voltage for one interval. The ideal grid rotates continuously.
    % Independent matrix-exponential discretization of the plant.
    I=eye(2); Z=zeros(2); W=2*pi*cfg.f0*[0 -1;1 0];
    F=[-cfg.R*I/cfg.L I/cfg.L -I/cfg.L;Z Z Z;Z Z W];
    H=expm(cfg.Ts*F);
    cfg.A=H(1:2,1:2); cfg.B=H(1:2,3:6);
    % Explicit unit delay isolates the state update from the controller.
    delete_block(block);
    add_block('simulink/Math Operations/Gain',[mdl '/RLupdate'],...
        'Gain',mat2str([cfg.A cfg.B],17),'Multiplication','Matrix(K*u) (u vector)',...
        'Position',[522 430 618 514]);
    add_block('simulink/Discrete/Unit Delay',[mdl '/CurrentState'],...
        'InitialCondition','[0 0]','SampleTime','1e-4','Position',[329 452 384 492]);
    set_param([mdl '/RLupdate'],'Orientation','left');
    set_param([mdl '/CurrentState'],'Orientation','left');
    stage='install predictive power controller';
    add_block('simulink/Sources/Digital Clock',[mdl '/Time'],...
        'SampleTime','1e-4','Position',[60 60 124 90]);
    ctrl=[mdl '/PredictiveDPC'];
    add_block('simulink/User-Defined Functions/MATLAB Function',ctrl,...
        'Position',[284 68 509 348]);
    rt=sfroot;
    chart=rt.find('-isa','Stateflow.EMChart','Path',ctrl);
    assert(isscalar(chart),'Could not identify the new MATLAB Function block.');
    chart.Script=controllerText();
    add_block('simulink/Signal Routing/Demux',[mdl '/Currents'],...
        'Outputs','2','Position',[177 419 182 531]);
    add_block('simulink/Signal Routing/Mux',[mdl '/PlantInput'],...
        'Inputs','6','Position',[725 361 730 511]);
    add_block('simulink/Signal Routing/Mux',[mdl '/Capture'],...
        'Inputs','11','Position',[838 40 843 304]);
    set_param([mdl '/Scope'],'Position',[947 156 979 188]);
    wires={'Time/1','PredictiveDPC/1';'Currents/1','PredictiveDPC/2';...
        'Currents/2','PredictiveDPC/3';'CurrentState/1','Currents/1';...
        'Currents/1','PlantInput/1';'Currents/2','PlantInput/2';'RLupdate/1','CurrentState/1';...
        'PlantInput/1','RLupdate/1';'Capture/1','Scope/1';...
        'Currents/1','Capture/10';'Currents/2','Capture/11'};
    for u=1:9
        wires(end+1,:)={sprintf('PredictiveDPC/%d',u),sprintf('Capture/%d',u)}; %#ok<AGROW>
    end
    for u=1:4
        wires(end+1,:)={sprintf('PredictiveDPC/%d',u+5),sprintf('PlantInput/%d',u+2)}; %#ok<AGROW>
    end
    if isRT
        set_param([mdl '/Execution Time'],'Position',[304 598 456 658]);
        set_param([mdl '/Scope1'],'Position',[568 612 600 644]);
    end
    if withTS
        set_param([mdl '/Timestamp'],'Position',[779 565 915 625]);
        set_param([mdl '/Scope2'],'Position',[966 579 998 611]);
        wires=[wires;{'PredictiveDPC/1','Timestamp/1'}];
    end
    for w=1:size(wires,1)
        add_line(mdl,wires{w,1},wires{w,2},'autorouting','on');
    end
    stage='configure scope logging';
    % Use unique workspace names. An old scope value cannot be a new capture.
    names={['DPC12_V_' stamp],['DPC12_E_' stamp],['DPC12_T_' stamp]};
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
    fprintf('Predictive DPC ready | 8 states, 50 Hz simulated grid | %.0f us | %d samples expected\n', ...
        cfg.Ts*1e6,N);
    if ~isRT
        stage='offline simulation';
        simOut=sim(mdl,'ReturnWorkspaceOutputs','on');
        raw=struct('DPCData',simOut.get(names{1}));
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
        while toc(timerStart)<secondsPerRun*2+90
            drawnow; pause(0.05);
            if strcmp(get_param(mdl,'SimulationStatus'),'stopped') && ...
                    all(cellfun(@present,names)), break; end
        end
        raw=struct; keys={'DPCData','ExecTime','TimestampData'};
        for k=1:numel(names)
            if present(names{k}), raw.(keys{k})=evalin('base',names{k}); end
        end
        if numel(fieldnames(raw))~=numel(names) || ...
                ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
            save('Partial.mat','raw','cfg','names');
            error('DPC12:Capture','State %s. Received %d of %d logs. See Partial.mat.', ...
                get_param(mdl,'SimulationStatus'),numel(fieldnames(raw)),numel(names));
        end
    end
    stage='save raw data';
    save('Raw.mat','-struct','raw','-v7.3');
    fprintf('Raw data saved: %s\n',fullfile(dirRun,'Raw.mat'));
    clear release
    if isRT
        for k=1:numel(names)
            evalin('base',['clear ' names{k}]);
        end
    end

    stage='check timing capture';
    t=readLog(raw.TimestampData,cfg);
    e=readLog(raw.ExecTime,cfg)*1e6; e=e(2:end);
    a=metrics(t,e);
    save('timing.mat','t','e','cfg','-v7.3');
    writetable(a,'metrics.csv');
    for k=1:secondsPerRun
        ix=(k-1)*10000+(1:10000);
        w=metrics(t([ix ix(end)+1]),e(ix)); w.Second=k;
        if k==1, windows=w; else, windows=[windows;w]; end
    end
    writetable(windows,'windows.csv');
catch ME
    info=sprintf('TEST 12 | %s | %s\n%s\n%s\n',mode,stage,dirRun, ...
        getReport(ME,'extended','hyperlinks','off'));
    writeText('Error.txt',info);
    fprintf(2,'Failed at %s. Details: %s\n',stage,fullfile(dirRun,'Error.txt'));
    rethrow(ME)
end
end

function script=controllerText()
% Scalar ports allow both Scope and Timestamp logging in external mode.
lines={
'function [p,q,pr,qr,code,ua,ub,va,vb]=dpcStep(t,ia,ib)'
'%#codegen'
'% FCS-DPC for an ideal simulated grid. Currents are measured at time k.'
'Ts=1e-4; R=10; L=0.020; Vdc=12; w=2*pi*50;'
'k=round(t/Ts); th=w*Ts*k;'
'pr=0.5; qr=0;'
'if k>=300, pr=1; end'
'if k>=600, qr=0.3; end'
'va=3*sqrt(2)*cos(th); vb=3*sqrt(2)*sin(th);'
'p=1.5*(va*ia+vb*ib); q=1.5*(vb*ia-va*ib);'
'% Exact one-step predictor for sinusoidal grid and held inverter state.'
'co=cos(w*Ts); si=sin(w*Ts);'
'xa=co*va-si*vb; xb=si*va+co*vb;'
'A=exp(-R*Ts/L); B=(1-A)/R;'
'den=R*R+(w*L)^2;'
'cr=((co-A)*R+si*w*L)/den;'
'ci=(si*R-(co-A)*w*L)/den;'
'fa=A*ia-cr*va+ci*vb; fb=A*ib-ci*va-cr*vb;'
'best=1e30; code=0; ua=0; ub=0;'
'% State index = 4*Sa + 2*Sb + Sc. First minimum resolves ties.'
'for m=0:7'
'    sa=floor(m/4); sb=mod(floor(m/2),2); sc=mod(m,2);'
'    u1=Vdc/3*(2*sa-sb-sc); u2=Vdc/sqrt(3)*(sb-sc);'
'    y1=fa+B*u1; y2=fb+B*u2;'
'    ep=pr-1.5*(xa*y1+xb*y2);'
'    eq=qr-1.5*(xb*y1-xa*y2);'
'    cost=ep*ep+eq*eq;'
'    if cost<best'
'        best=cost; code=double(m); ua=u1; ub=u2;'
'    end'
'end'
'end'};
script=strjoin(lines,newline);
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
        error('DPC12:Busy','Another kernel job or timer is active. It was left untouched. Run rtwho.');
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
    warning('DPC12:Stop','%s',ME.message);
end
try
    if strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','disconnect');
        drawnow;
    end
    close_system(mdl,0);
catch ME
    warning('DPC12:Close','%s',ME.message);
end
end

function v=readLog(s,c)
assert(isstruct(s) && isfield(s,'time') && isfield(s,'signals') && ...
    isscalar(s.signals),'Expected one Scope signal saved as Structure With Time.');
t=double(s.time(:)); v=double(s.signals.values(:));
assert(numel(v)==c.N && numel(t)==c.N && isreal(v) && ...
    all(isfinite(v)) && all(isfinite(t)) && max(abs(t-(0:c.N-1)'*c.Ts))<1e-7, ...
    'Expected %d points at 100 us, received %d. Check Raw.mat.',c.N,numel(v));
end

function writeText(file,msg)
fid=fopen(file,'wt');
if fid<0, warning('DPC12:Log','Cannot write %s',file); return; end
fprintf(fid,'%s',msg);
fclose(fid);
end
