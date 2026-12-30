% Public edition by Farhood Jahanian and Alborz Seifaei. Default mode is offline.
function outFile=Test13_DPC_Delay_Auto(mode)
% Test 13 | Delay compensation in FCS-DPC | 100 us | simulated plant only.
% Test13_DPC_Delay_Auto('all') runs offline, RT and jitter in one fresh batch.
% Use 'offline', 'rt' or 'jitter' for a single mode. See README.txt.
% 'resume' continues the latest plan. 'report' reads a completed batch.
% A: immediate application, one-step prediction (Test 12).
% B: one-sample actuation delay, controller ignores the delay.
% C: same delay, predictor propagates the pending command then tests k+2.
% All cases use the CURRENT reference and no preview of scheduled steps.
% Command code at k and applied voltage at k are both logged.
% The initial pending code is zero. No PWM and no added wall-clock waits
% inside the plant. Jitter is examined separately using kernel timestamps.
clc;
if nargin==0, mode='offline'; end
mode=validatestring(mode,{'all','offline','rt','jitter','resume','report'});
srcM=[mfilename('fullpath') '.m'];
here=fileparts(srcM);
root=fullfile(here,'results');
modes={'offline','rt','jitter'};
files={'T13_Base.slx','T13_Base_RT.slx','T13_Base_RT_Jitter.slx'};
if any(strcmp(mode,{'resume','report'}))
    list=dir(fullfile(root,'Batch_*','Plan.mat'));
    if strcmp(mode,'report')
        ok=arrayfun(@(x)isfile(fullfile(x.folder,'Finished.mat')),list);
        list=list(ok);
    end
    assert(~isempty(list),'No matching batch. Start with Test13_DPC_Delay_Auto(''all'').');
    folders=sort({list.folder}); batch=folders{end};
    plan=load(fullfile(batch,'Plan.mat'),'whichModes'); whichModes=plan.whichModes;
    assert(strcmp(fileread(srcM),fileread(fullfile(batch,'Test13_DPC_Delay_Auto.m'))), ...
        'Runner changed. Start a new batch with Test13_DPC_Delay_Auto(''all'').');
else
    if strcmp(mode,'all'), whichModes=1:3; else, whichModes=find(strcmp(mode,modes)); end
    src=fullfile(here,'templates');
    for m=whichModes
        assert(isfile(fullfile(src,files{m})),'Missing local template: %s',files{m});
    end
    batch=fullfile(root,['Batch_' stampNow()]);
    assert(~isfolder(batch),'Batch name collision. Retry in a second.');
    mkdir(batch); mkdir(fullfile(batch,'templates'));
    copyfile(srcM,fullfile(batch,'Test13_DPC_Delay_Auto.m'));
    for m=whichModes
        copyfile(fullfile(src,files{m}),fullfile(batch,'templates',files{m}));
    end
    save(fullfile(batch,'Plan.mat'),'whichModes');
end
templates=fullfile(batch,'templates');
labels={'Instant','Delayed','Comp'};
try
    done=0; total=3*numel(whichModes); R=cell(3,3);
    for m=whichModes
        for c=1:3
            item=sprintf('%s_%s',modes{m},labels{c});
            stepFolder=fullfile(batch,item);
            if ~isfolder(stepFolder), mkdir(stepFolder); end
            marker=fullfile(stepFolder,'Validated.mat');
            fprintf('\nTEST 13 | %d/%d | %s\n',done+1,total,item);
            if isfile(marker)
                prev=load(marker,'sub'); dirRun=fullfile(stepFolder,prev.sub);
            else
                assert(~strcmp(mode,'report'),'Missing validated result for %s.',item);
                if done>0 && m>1, pause(2); end
                dirRun=oneRun(modes{m},templates,stepFolder,c,labels{c});
                [~,sub]=fileparts(dirRun); save(marker,'sub');
            end
            run=load(fullfile(dirRun,'Analysis.mat'),'result','samples','summary','cfg');
            assert(strcmp(run.cfg.mode,modes{m}) && run.cfg.scenario==c && ...
                run.cfg.N==1001 && run.cfg.Ts==1e-4 && height(run.samples)==1001,'Batch index mismatch.');
            run.folder=dirRun; R{m,c}=run; done=done+1;
        end
    end
    [msg,outFile]=compareRuns(batch,R,whichModes,modes,labels);
    assert(isfile(outFile) && isfile([fileparts(outFile) '.zip']),'Incomplete report.');
    save(fullfile(batch,'Finished.mat'),'whichModes');
    drawnow; clc;
    fprintf('%s\nSaved: %s\nReport ZIP: %s.zip\n',msg,outFile,fileparts(outFile));
catch ME
    file=fullfile(batch,['Error_' stampNow() '.txt']);
    writeText(file,getReport(ME,'extended','hyperlinks','off'));
    drawnow; clc;
    fprintf(2,'TEST 13 | %d/%d captures loaded | %s\n',done,total,file);
    fprintf(2,'To continue this batch: Test13_DPC_Delay_Auto(''resume'')\n');
    rethrow(ME)
end
end

function stamp=stampNow()
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
end

function dirRun=oneRun(mode,templates,root,scenario,label)
switch mode
    case 'offline', suffix=''; N=1001;
    case 'rt', suffix='_RT'; N=1001;
    case 'jitter', suffix='_RT_Jitter'; N=1001;
end
isRT=~strcmp(mode,'offline'); withTS=strcmp(mode,'jitter');
src=fullfile(templates,['T13_Base' suffix '.slx']);
assert(isfile(src),'Missing template: %s',src);
stamp=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
dirRun=fullfile(root,stamp(10:end));
assert(~isfolder(dirRun),'This run folder already exists. Retry in a second.');
mkdir(dirRun);
fprintf('\n=== TEST 13 | Predictive DPC | %s ===\n%s\n',upper(mode),dirRun);
prev=pwd; restore=onCleanup(@()cd(prev));
cd(dirRun);
mdl=['D13' num2str(scenario) suffix '_' stamp(10:end)];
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
        'Vphase',3,'N',N,'mode',mode,'scenario',scenario,'label',label);
    stage='configure discrete closed-loop simulation';
    set_param(mdl,'StopTime','0.1','StartTime','0',...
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
    chart.Script=controllerText(scenario);
    % Discrete register. B and C apply command(k-1). A bypasses it.
    add_block('simulink/Discrete/Unit Delay',[mdl '/PendingCode'],...
        'InitialCondition','0','SampleTime','1e-4','Position',[354 374 404 408]);
    set_param([mdl '/PendingCode'],'Orientation','left');
    add_block('simulink/Signal Routing/Demux',[mdl '/Currents'],...
        'Outputs','2','Position',[177 419 182 531]);
    add_block('simulink/Signal Routing/Mux',[mdl '/PlantInput'],...
        'Inputs','6','Position',[725 361 730 511]);
    add_block('simulink/Signal Routing/Mux',[mdl '/Capture'],...
        'Inputs','12','Position',[838 40 843 304]);
    set_param([mdl '/Scope'],'Position',[947 156 979 188]);
    wires={'Time/1','PredictiveDPC/1';'Currents/1','PredictiveDPC/2';...
        'Currents/2','PredictiveDPC/3';'CurrentState/1','Currents/1';...
        'Currents/1','PlantInput/1';'Currents/2','PlantInput/2';'RLupdate/1','CurrentState/1';...
        'PlantInput/1','RLupdate/1';'Capture/1','Scope/1';...
        'Currents/1','Capture/10';'Currents/2','Capture/11';...
        'PredictiveDPC/5','PendingCode/1';'PendingCode/1','PredictiveDPC/4';...
        'PredictiveDPC/10','Capture/12'};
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
    names={['DPC13_V_' stamp],['DPC13_E_' stamp],['DPC13_T_' stamp]};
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
        while toc(timerStart)<45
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
            error('DPC13:Capture','State %s. Received %d of %d logs. See Partial.mat.', ...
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
    stage='finish capture';
    save('Complete.mat','result','cfg','summary');
    fprintf('DONE | %s\n',dirRun);
catch ME
    info=sprintf('TEST 13 | %s | %s\n%s\n%s\n',mode,stage,dirRun, ...
        getReport(ME,'extended','hyperlinks','off'));
    writeText('Error.txt',info);
    fprintf(2,'Failed at %s. Details: %s\n',stage,fullfile(dirRun,'Error.txt'));
    rethrow(ME)
end
end

function script=controllerText(scenario)
% Scalar ports allow both Scope and Timestamp logging in external mode.
lines={
'function [p,q,pr,qr,code,ua,ub,va,vb,applied]=dpcStep(t,ia,ib,pending)'
'%#codegen'
sprintf('scenario=%d;',scenario)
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
'% Decode command currently in the register. Initially 000.'
'sa0=floor(pending/4); sb0=mod(floor(pending/2),2); sc0=mod(pending,2);'
'ua0=Vdc/3*(2*sa0-sb0-sc0); ub0=Vdc/sqrt(3)*(sb0-sc0);'
'fa=A*ia-cr*va+ci*vb; fb=A*ib-ci*va-cr*vb;'
'if scenario==3'
'    % First propagate the known voltage currently applied to the filter.'
'    ia1=fa+B*ua0; ib1=fb+B*ub0;'
'    fa=A*ia1-cr*xa+ci*xb; fb=A*ib1-ci*xa-cr*xb;'
'    % Compare candidates at k+2 using the setpoint available at k.'
'    xa2=co*xa-si*xb; xb2=si*xa+co*xb; xa=xa2; xb=xb2;'
'end'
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
'applied=code;'
'if scenario~=1'
'    applied=pending; ua=ua0; ub=ub0;'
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
        error('DPC13:Busy','Another kernel job or timer is active. It was left untouched. Run rtwho.');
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
    warning('DPC13:Stop','%s',ME.message);
end
try
    if strcmpi(get_param(mdl,'SimulationMode'),'external') && ...
            ~strcmp(get_param(mdl,'SimulationStatus'),'stopped')
        set_param(mdl,'SimulationCommand','disconnect');
        drawnow;
    end
    close_system(mdl,0);
catch ME
    warning('DPC13:Close','%s',ME.message);
end
end

function [z,data,msg]=analyze(raw,c)
n=c.N; t=double(raw.DPCData.time(:));
assert(numel(t)==n && all(isfinite(t)) && max(abs(t-(0:n-1)'*c.Ts))<1e-10,...
    'Invalid plant time grid. Expected 1001 samples at 100 us.');
sig=raw.DPCData.signals;
Y=[];
for m=1:numel(sig)
    part=squeeze(double(sig(m).values));
    if size(part,1)~=n && size(part,2)==n, part=part.'; end
    assert(size(part,1)==n,'Unexpected Scope dimensions. Check Raw.mat.');
    Y=[Y part]; %#ok<AGROW>
end
assert(isequal(size(Y),[n 12]) && isreal(Y) && all(isfinite(Y(:))),...
    'Expected N-by-12 [p q pref qref command ua ub va vb ia ib applied].');
k=(0:n-1)'; w=2*pi*c.f0;
P=Y(:,1); Q=Y(:,2); pr=Y(:,3); qr=Y(:,4); cmd=Y(:,5); code=Y(:,12);
U=complex(Y(:,6),Y(:,7)); V=complex(Y(:,8),Y(:,9)); I=complex(Y(:,10),Y(:,11));
assert(all(cmd==fix(cmd) & cmd>=0 & cmd<=7),'Invalid selected states.');
expected=cmd;
if c.scenario>1, expected=[0;cmd(1:end-1)]; end
z.delayMismatch=nnz(code~=expected);
assert(z.delayMismatch==0,'Actuation delay mismatch. Review Raw.mat.');
assert(isequal(pr,0.5+0.5*(k>=300)) && isequal(qr,0.3*(k>=600)),'Check setpoints.');
% The plant uses expm. Audit each choice using an independent complex solution.
vg=sqrt(2)*c.Vphase*exp(1j*w*k*c.Ts);
g=dec2bin(0:7,3)-'0';
vectors=(2*c.Vdc/3)*(g*[1;exp(2j*pi/3);exp(-2j*pi/3)]);
vectors([1 8])=0;
assert(max(abs(V-vg))<1e-10 && max(abs(U-vectors(code+1)))<1e-10,'Voltage mismatch.');
a=exp(-c.Ts*c.R/c.L); b=(1-a)/c.R;
h=(exp(1j*w*c.Ts)-a)/(c.R+1j*w*c.L);
xp=I; vp=vg;
if c.scenario==3
    xp=a*I-h*vg+b*vectors(code+1);
    vp=vg*exp(1j*w*c.Ts);
end
candidates=a*xp-h*vp+b*vectors.';
powers=1.5*(vp*exp(1j*w*c.Ts)).*conj(candidates);
cost=abs(powers-complex(pr,qr)).^2;
[minimum,pick]=min(cost,[],2);
chosen=cost(sub2ind(size(cost),k+1,cmd+1));
z.excess=max(chosen-minimum);
assert(z.excess<1e-10,'A state choice did not minimize the configured cost.');
z.tieDiff=nnz(pick-1~=cmd);
ir=zeros(n,1);
for m=1:n-1
    ir(m+1)=a*ir(m)+b*vectors(code(m)+1)-h*vg(m);
end
z.plantErr=max(abs(ir-I));
% Reconstruct phase quantities and verify powers in abc.
rot=[1 exp(-2j*pi/3) exp(2j*pi/3)];
v=real(V*rot); i=real(I*rot);
pa=sum(v.*i,2); qa=sum((v(:,[2 3 1])-v(:,[3 1 2])).*i,2)/sqrt(3);
z.pCheck=max(abs(P-pa)); z.qCheck=max(abs(Q-qa));
assert(max([z.plantErr z.pCheck z.qCheck])<1e-9,'Plant or power audit failed.');
% Integrate complex power over each interval for a rotating grid and
% constant converter voltage. This is postprocessing, outside the RT loop.
% i(u) = U/R + D*exp(-R*u/L) - V*exp(j*w*u)/(R+j*w*L).
Z=c.R+1j*w*c.L; D=I-U/c.R+V/Z;
l1=1j*w*c.Ts; l2=l1-c.R*c.Ts/c.L;
Sbar=1.5*V.*(conj(U/c.R)*(exp(l1)-1)/l1+conj(D)*(exp(l2)-1)/l2-conj(V/Z));
Sbar(end)=NaN; % terminal sample has no applied interval
z.P=P; z.Q=Q; z.code=code; z.cmd=cmd; z.mode=c.mode; z.N=n; z.ts=c.Ts;
z.peakI=max(abs(i(:)));
states=g(code+1,:);
z.edges=sum(abs(diff(states(1:end-1,:),1,1)),1);
z.windows=[10 30;40 60;80 100;30 35;60 65;0 100];
z.metrics=zeros(size(z.windows,1),8);
for m=1:size(z.windows,1)
    ix=(z.windows(m,1)*10+1):(z.windows(m,2)*10);
    z.metrics(m,:)=[pr(ix(1)),qr(ix(1)),mean(P(ix)),mean(Q(ix)),...
        sqrt(mean((P(ix)-pr(ix)).^2)),sqrt(mean((Q(ix)-qr(ix)).^2)),...
        real(mean(Sbar(ix))),imag(mean(Sbar(ix)))];
end
z.metrics(6,1:2)=NaN; % references change in this full-run window
z.pFinal=z.metrics(3,3); z.qFinal=z.metrics(3,4);
z.pRmse=z.metrics(3,5); z.qRmse=z.metrics(3,6);
z.pTime=z.metrics(3,7); z.qTime=z.metrics(3,8);
data=array2table([t Y states i P-pr Q-qr real(Sbar) imag(Sbar) chosen minimum],...
    'VariableNames',{'ModelTime_s','P_W','q_var','Pref_W','qref_var','Command',...
    'Ualpha_V','Ubeta_V','Valpha_V','Vbeta_V','Ialpha_A','Ibeta_A','Applied',...
    'Sa','Sb','Sc','Ia_A','Ib_A','Ic_A','Perror_W','qError_var',...
    'Pstep_W','qStep_var','Cost','MinimumCost'});
msg=sprintf(['\n===== TEST 13 | PREDICTIVE DPC | %s =====\n' ...
    'Simulated grid 3 V phase RMS, 50 Hz | DC 12 V | 10 ohm, 20 mH per phase\n' ...
    '100 us | %d samples | 8 choices per tick | %s | no carrier\n' ...
    'Positive p to grid, positive q for lagging injected current. Units W and var.\n' ...
    'Window (ms)   pRef   qRef    pMean    qMean    pRMSE    qRMSE    pTime    qTime\n'],upper(c.mode),n,c.label);
for m=1:size(z.windows,1)
    msg=[msg sprintf('[%2d,%3d)    %5.2f  %5.2f  %7.4f  %7.4f  %7.4f  %7.4f  %7.4f  %7.4f\n',...
        z.windows(m,:),z.metrics(m,:))]; %#ok<AGROW>
end
msg=[msg sprintf(['Mean/RMSE at step starts. Time columns integrate each nominal interval.\n' ...
    'Peak phase current %.6f A | leg changes A/B/C %d/%d/%d over 1000 applied states\n' ...
    'Max cost excess %.3e | differences from first minimum %d | max state error %.3e A\n' ...
    'Max power disagreement vs abc %.3e W / %.3e var\n'],...
    z.peakI,z.edges,z.excess,z.tieDiff,z.plantErr,z.pCheck,z.qCheck)];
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

function [msg,outFile]=compareRuns(batch,R,whichModes,modes,labels)
tag=char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
target=fullfile(batch,['Report_' tag]);
mkdir(target);
copyfile(fullfile(batch,'Test13_DPC_Delay_Auto.m'),target);
outFile=fullfile(target,'CopyMe.txt');
msg=sprintf(['===== TEST 13 | FCS-DPC | 100 us | 1001 samples/run =====\n' ...
    '12 V DC | simulated grid 3 V phase RMS, 50 Hz | 10 ohm, 20 mH\n' ...
    'Instant = no delay | Delayed = 1 tick ignored | Comp = 1 tick with k+2 prediction\n' ...
    'Current reference only. Initial pending state 000. Positive p to grid.\n' ...
    'p: 0.5 -> 1 W at 30 ms | q: 0 -> 0.3 var at 60 ms\n' ...
    'Final window [80,100) ms. Sampled means and tracking RMSE in W / var.\n' ...
    'Mode     Case       pMean    qMean    pRMSE    qRMSE    pTime    qTime   PeakI(A)\n']);
detail=''; rows=cell(0,14);
for m=whichModes
    for c=1:3
        run=R{m,c}; z=run.result; prefix=[modes{m} '_' labels{c} '_'];
        msg=[msg sprintf('%-8s %-8s %8.5f %8.5f %8.5f %8.5f %8.5f %8.5f %8.5f\n',...
            modes{m},labels{c},z.metrics(3,3:8),z.peakI)]; %#ok<AGROW>
        detail=[detail sprintf('\n%s\n%s\n',run.folder,run.summary)]; %#ok<AGROW>
        for w=1:size(z.windows,1)
            rows(end+1,:)=[{modes{m},labels{c}},num2cell([z.windows(w,:) ...
                z.metrics(w,:) z.peakI sum(z.edges)])]; %#ok<AGROW>
        end
        for file={'Raw.mat','Samples.csv','Summary.txt','Analysis.mat'}
            copyfile(fullfile(run.folder,file{1}),fullfile(target,[prefix file{1}]));
        end
        sf=dir(fullfile(run.folder,'D13*.slx'));
        assert(isscalar(sf),'Expected one generated model in %s.',run.folder);
        copyfile(fullfile(run.folder,sf.name),fullfile(target,sf.name));
    end
end
T=cell2table(rows,'VariableNames',{'Mode','CaseName','From_ms','ToExclusive_ms',...
    'Pref_W','qRef_var','Pmean_W','qMean_var','Prmse_W','qRmse_var','Ptime_W','qTime_var',...
    'PeakCurrentFull_A','LegChangesFull'});
writetable(T,fullfile(target,'Tracking.csv'));
refMode=whichModes(1);
if any(whichModes==2), refMode=2; end
msg=[msg sprintf(['\nTracking RMSE | %s | all samples in each window\n' ...
    'Window (ms)      Instant p/q      Delayed p/q         Comp p/q\n'],upper(modes{refMode}))];
for w=[1 2 3 4 5 6]
    y=zeros(1,6);
    for c=1:3, y(2*c-1:2*c)=R{refMode,c}.result.metrics(w,5:6); end
    msg=[msg sprintf('[%2d,%3d)      %7.4f / %.4f   %7.4f / %.4f   %7.4f / %.4f\n',...
        R{refMode,1}.result.windows(w,:),y)]; %#ok<AGROW>
end
d=R{refMode,2}.result.metrics; b=R{refMode,3}.result.metrics;
reduction=100*(1-b(:,5:6)./max(d(:,5:6),eps));
msg=[msg sprintf(['RMSE reduction, Comp vs Delayed (negative = worse)\n' ...
    'Final p %+.2f %% | q %+.2f %% | Full p %+.2f %% | q %+.2f %%\n'],...
    reduction(3,:),reduction(6,:))];
if numel(whichModes)>1
    msg=[msg sprintf('\nAcross modes vs offline | mismatches: commanded / applied | max p / q difference\n')];
    for c=1:3
        a=R{1,c}.result;
        for m=2:3
            b=R{m,c}.result;
            msg=[msg sprintf('%-8s %-7s %4d / %4d | %.3e W / %.3e var\n',...
                labels{c},modes{m},nnz(a.cmd~=b.cmd),nnz(a.code~=b.code),...
                max(abs(a.P-b.P)),max(abs(a.Q-b.Q)))]; %#ok<AGROW>
        end
    end
end
msg=[msg sprintf('All loaded runs passed delay, prediction-cost, plant and abc power checks.\n')];
if any(whichModes>1)
    msg=[msg sprintf('\nExecution (us)          Mean      P99      Max    >100 us\n')];
    for m=whichModes(whichModes>1)
        for c=1:3
            z=R{m,c}.result;
            msg=[msg sprintf('%-8s %-8s   %8.4f %8.4f %8.4f   %d\n',modes{m},labels{c},...
                z.eMean,z.e99,z.eMax,z.over)]; %#ok<AGROW>
        end
    end
end
if any(whichModes==3)
    msg=[msg sprintf(['Timestamp (us) | errors about 100 us | 1000 intervals each\n' ...
        'Case        Mean dt      RMS     P99abs   MaxAbs   abs>5   non-increasing\n'])];
    for c=1:3
        z=R{3,c}.result;
        msg=[msg sprintf('%-8s  %10.5f  %8.4f %8.4f %8.4f %6d %6d\n',...
            labels{c},z.meanInterval,z.jRms,z.p99,z.jMax,z.gt5,z.noninc)]; %#ok<AGROW>
        if z.noninc>0 || abs(z.meanInterval-100)>1
            msg=[msg sprintf('WARNING: %s timestamp consistency or rate check failed.\n',labels{c})]; %#ok<AGROW>
        end
    end
end
msg=[msg sprintf('Modeled delay is distinct from measured jitter. Separate runs. No deadline verdict.\n')];
writeText(outFile,msg); writeText(fullfile(target,'Details.txt'),[msg detail]);
makeFigures(R,refMode,modes,labels,whichModes,target);
files=dir(target); files=files(~[files.isdir]);
zip([target '.zip'],{files.name},target);
end

function makeFigures(R,m,modes,labels,whichModes,target)
colors=[.10 .28 .43;.79 .30 .07;0 .46 .40];
t=R{m,1}.samples.ModelTime_s*1e3;
f=figure('Name','Test 13 | Tracking','Color','w','NumberTitle','off','Position',[60 60 1120 725]);
tiledlayout(3,2,'TileSpacing','compact','Padding','compact');
for c=1:3
    T=R{m,c}.samples;
    nexttile; plot(t,T.P_W,'Color',colors(c,:)); hold on
    stairs(t,T.Pref_W,'k--','LineWidth',1.4); grid on
    title([labels{c} ' | active power']); ylabel('p (W)'); xlim([0 100]);
    if c==3, xlabel('Model time (ms)'); end
    nexttile; plot(t,T.q_var,'Color',colors(c,:)); hold on
    stairs(t,T.qref_var,'k--','LineWidth',1.4); grid on
    title([labels{c} ' | imaginary power']); ylabel('q (var)'); xlim([0 100]);
    if c==3, xlabel('Model time (ms)'); end
end
ax=findall(f,'Type','axes');
for what={'p (W)','q (var)'}
    matching=ax(arrayfun(@(x)strcmp(x.YLabel.String,what{1}),ax));
    if numel(matching)==3
        yl=vertcat(matching.YLim);
        set(matching,'YLim',[min(yl(:,1)) max(yl(:,2))]);
    end
end
sgtitle(['Test 13 | ' upper(modes{m}) ' | dashed lines show the references']);
drawnow; exportgraphics(f,fullfile(target,'Tracking.png'),'Resolution',160);
f=figure('Name','Test 13 | Delay comparison','Color','w','NumberTitle','off','Position',[75 75 1100 660]);
tiledlayout(2,2,'TileSpacing','compact');
for h=1:2
    nexttile; hold on
    for c=1:3
        T=R{m,c}.samples;
        if h==1, y=T.P_W; goal=T.Pref_W; else, y=T.q_var; goal=T.qref_var; end
        plot(t,y,'Color',colors(c,:),'LineWidth',1.1);
    end
    stairs(t,goal,'k--','LineWidth',1.35);grid on; xlabel('Model time (ms)');
    xlim(30*h+[-1 4]);
    if h==1, title('Active power step');ylabel('p (W)');
    else, title('Imaginary power step');ylabel('q (var)');end
    legend([labels {'Reference'}],'Location','best');
end
for h=1:2
    nexttile; y=zeros(4,3);
    for c=1:3, y(:,c)=R{m,c}.result.metrics([1 2 3 6],4+h); end
    bars=bar(y);
    for c=1:3, bars(c).FaceColor=colors(c,:); end
    xticklabels({'10-30','40-60','80-100','0-100'});xlabel('Window (ms)');grid on
    if h==1, title('Active power tracking RMSE');ylabel('W');
    else, title('Imaginary power tracking RMSE');ylabel('var');end
end
sgtitle(['Test 13 | ' upper(modes{m}) ' | same reference, no preview']);
drawnow; exportgraphics(f,fullfile(target,'Comparison.png'),'Resolution',160);
if ~any(whichModes>1), return; end
f=figure('Name','Test 13 | Timing','Color','w','NumberTitle','off','Position',[90 70 1110 700]);
tiledlayout(3,2,'TileSpacing','compact');
em=max(2,m); xmax=0; jmax=0;
for c=1:3
    xmax=max(xmax,R{em,c}.result.eMax);
    if any(whichModes==3), jmax=max(jmax,R{3,c}.result.jMax); end
end
for c=1:3
    nexttile; e=R{em,c}.samples.PreviousExecution_us(2:end);
    plot(t(2:end),e,'Color',colors(c,:)); grid on; ylim([0 max(1,1.1*xmax)]);
    title([labels{c} ' | ' upper(modes{em}) ' execution']);ylabel('Time (\mus)');
    if c==3, xlabel('Report time in model (ms)');end
    nexttile
    if any(whichModes==3)
        plot(R{3,c}.samples.Jitter_us(2:end),'Color',colors(c,:)); grid on
        title([labels{c} ' | timestamp error']);ylabel('Error (\mus)');
        ylim([-1 1]*max(1,1.1*jmax));
        if c==3, xlabel('Interval');end
    else
        histogram(e,35,'FaceColor',colors(c,:));grid on
        title([labels{c} ' | distribution']);ylabel('Steps');xlabel('Execution (\mus)');
    end
end
sgtitle('Test 13 | measured timing, 100 us nominal step');
drawnow; exportgraphics(f,fullfile(target,'Timing.png'),'Resolution',160);
end

function writeText(file,msg)
fid=fopen(file,'wt');
if fid<0, warning('DPC13:Log','Cannot write %s',file); return; end
fprintf(fid,'%s',msg);
fclose(fid);
end
