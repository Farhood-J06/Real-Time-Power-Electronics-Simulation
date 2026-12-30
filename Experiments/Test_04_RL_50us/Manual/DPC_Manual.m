function varargout = DPC_Manual(action, varargin)
% Farhood DPC manual experiment helper, MATLAB R2024b.
% Commands: DPC_Manual('open'); DPC_Manual('save'); DPC_Manual('close');
% Sine variants: DPC_Manual('open','timestamp') or DPC_Manual('open','base').
% Optional offline reference: DPC_Manual('offline').
% This helper never starts a real-time simulation, resets the kernel, or exits MATLAB.
root = fileparts(mfilename('fullpath'));
cfg = jsondecode(fileread(fullfile(root,'experiment.json')));
key = 'FarhoodDPC_ManualActive';
switch lower(char(action))
    case 'open'
        assert(~isappdata(0,key),'Close the preceding DPC trial first: DPC_Manual(''save'') then DPC_Manual(''close'').');
        models = find_system('SearchDepth',0,'Type','block_diagram');
        for k = 1:numel(models)
            m0 = models{k};
            if strcmp(get_param(m0,'BlockDiagramType'),'model')
                assert(strcmp(get_param(m0,'SimulationStatus'),'stopped'), ...
                    'Another model is active: %s. Stop and disconnect it first.',m0);
            end
        end
        item = selectModel(cfg,varargin);
        assert(~bdIsLoaded(item.rt),'This model is already open. Close it before starting a new trial.');
        assert(~evalin('base','exist(''MatrixCapture'',''var'')'), ...
            'MatrixCapture already exists. Save prior work and open a fresh MATLAB session.');
        folder = newFolder(root,item.variant);
        home = pwd;
        cd(root);
        setappdata(0,key,struct('item',item,'root',root,'folder',folder,'home',home));
        try
            sldiagviewer.diary(fullfile(folder,'Diagnostics.txt'));
            lib = fullfile(matlabroot,'toolbox','sldrt','lib',computer('arch'));
            assert(isfolder(lib),'Missing Desktop Real-Time libraries.');
            open_system(fullfile(root,[item.rt '.slx']));
            set_param(item.rt,'TargetPreCompLibLocation',lib);
        catch e
            writeText(fullfile(folder,'Open_Error.txt'),getReport(e,'extended','hyperlinks','off'));
            fprintf(2,'Model open failed. Diagnostic folder: %s\n',folder);
            rethrow(e)
        end
        fprintf('Opened %s. In Desktop Real-Time, select Run in Kernel, then click Run in Real Time.\n',item.rt);
        fprintf('After it finishes, or an error appears: DPC_Manual(''save'')\nFolder: %s\n',folder);
        if nargout,varargout={folder};end
    case 'save'
        state = current(key,root);
        if bdIsLoaded(state.item.rt)
            simstatus=get_param(state.item.rt,'SimulationStatus');
            try, target=get_param(state.item.rt,'ExtModeTargetSimStatus'); catch, target='unknown'; end
            assert(~any(strcmp(simstatus,{'running','paused','initializing','terminating','updating'})) && ...
                ~any(strcmpi(target,{'running','paused'})), ...
                'Wait until the model ends, or stop it, before saving.');
        else
            simstatus='notLoaded'; target='unknown';
        end
        raw=[]; if evalin('base','exist(''MatrixCapture'',''var'')'),raw=evalin('base','MatrixCapture');end
        folder=snapshotDir(state.folder,'capture');
        info=struct('test',cfg.id,'variant',state.item.variant,'nominal_step_us',cfg.step_us, ...
            'simulink_status',simstatus,'external_status',target,'matlab_version',version, ...
            'created_utc',utcNow(),'status','NO_VALID_CAPTURE');
        save(fullfile(folder,'Raw_Capture.mat'),'raw','info');
        try
            info=readCapture(raw,state.item,cfg,folder,info);
        catch e
            info.note=e.message;
        end
        writeText(fullfile(folder,'Result.json'),jsonencode(info,'PrettyPrint',true));
        fprintf('Saved %s\nStatus: %s\n',folder,info.status);
        if nargout,varargout={folder};end
    case 'close'
        state = current(key,root);
        assert(~isempty(dir(fullfile(state.folder,'capture_*','Result.json'))), ...
            'Save results first: DPC_Manual(''save''). This also saves a no-data outcome.');
        m=state.item.rt;
        q=struct('model',m,'ended_utc',utcNow(),'simulation','notLoaded','target','unknown','model_closed',false,'message','');
        if bdIsLoaded(m)
            try
                s=get_param(m,'SimulationStatus');
                if any(strcmp(s,{'running','paused','initializing','terminating','updating'}))
                    set_param(m,'SimulationCommand','stop'); pause(.3);
                end
                try, set_param(m,'SimulationCommand','disconnect'); catch, end
                for j=1:20
                    drawnow; pause(.1);
                    s=get_param(m,'SimulationStatus');
                    try, e=get_param(m,'ExtModeTargetSimStatus'); catch, e='unknown'; end
                    if strcmp(s,'stopped')&&any(strcmpi(e,{'notConnected','unknown'})),break,end
                end
                q.simulation=s; q.target=e;
                if strcmp(s,'stopped')&&any(strcmpi(e,{'notConnected','unknown'}))
                    close_system(m,0); % Close only this extracted model, without saving changes.
                else
                    q.message='Connection is not confirmed closed. Use Stop/Disconnect in this model before running another test.';
                end
            catch e
                q.message=e.message;
            end
        end
        q.model_closed=~bdIsLoaded(m);
        try, sldiagviewer.diary('off'); catch, end
        try, q.kernel_status=evalc('rtwho'); catch e, q.kernel_status=e.message; end
        writeText(fullfile(state.folder,'Close_Status.json'),jsonencode(q,'PrettyPrint',true));
        if q.model_closed
            rmappdata(0,key);
            fprintf('Model closed. Confirm no running timers in Close_Status.json. Exit MATLAB completely before the next test.\n');
        else
            fprintf(2,'Model not closed. Do not start another trial. %s\n',q.message);
        end
        fprintf('Results folder: %s\n',state.folder);
        if nargout,varargout={state.folder};end
    case 'offline'
        assert(~isappdata(0,key),'Close the open real-time trial first.');
        item=selectModel(cfg,varargin); m=item.offline;
        assert(~bdIsLoaded(m),'Close the offline model before running this in a fresh trial.');
        load_system(fullfile(root,[m '.slx'])); clean=onCleanup(@()close_system(m,0));
        s=sim(m); q=s.get('yout'); t=q.time(:); y=q.signals.values(:);
        h=cfg.step_us*1e-6; n=round(.1/h)+1;
        assert(numel(t)==n&&numel(y)==n&&all(isfinite([t;y]))&&max(abs(t-(0:n-1)'*h))<1e-9,'Unexpected offline sample grid.');
        r=reference(cfg.kind,t); d=y-r;
        folder=newFolder(root,[item.variant '_offline']);
        writetable(table(t,y,r,d),fullfile(folder,'Offline_Data.csv'));
        save(fullfile(folder,'Offline_Raw.mat'),'q');
        info=struct('status','OFFLINE_ONLY','test',cfg.id,'variant',item.variant,'n',n,'nominal_step_us',cfg.step_us, ...
            'normalized_rmse_pct',100*norm(d)/norm(r),'max_abs_error',max(abs(d)));
        writeText(fullfile(folder,'Result.json'),jsonencode(info,'PrettyPrint',true));
        fprintf('Offline reference only, no real-time evidence: %s\n',folder);
        if nargout,varargout={folder};end
    otherwise
        error('Use open, save, close, or offline.');
end
end

function info=readCapture(raw,item,cfg,folder,info)
assert(isscalar(raw)&&isstruct(raw)&&isfield(raw,'time')&&isfield(raw,'signals')&&~isempty(raw.time),'No nonempty scope data was exported.');
assert(isfield(raw,'blockName')&&strcmp(char(raw.blockName),[item.rt '/Scope']),'Scope source is missing or does not match this trial.');
t=raw.time(:); d=raw.signals.values; if size(d,1)~=numel(t)&&size(d,2)==numel(t),d=d.';end
ch=2+double(item.timestamp); info.raw_samples=numel(t);
assert(size(d,1)==numel(t)&&size(d,2)==ch,'Capture dimensions do not match model channels.');
names={'model_s','output','execution_s','kernel_timestamp_s'};
writetable(array2table([t,d],'VariableNames',names(1:ch+1)),fullfile(folder,'Unfiltered_Capture.csv'));
h=cfg.step_us*1e-6; n=round(.1/h)+1; start=find(abs(t)<h/10,1);
assert(~isempty(start)&&start+n-1<=numel(t),'Complete 0 to 0.1 s model-time window was not found.');
ix=start+(0:n-1); t=t(ix); y=d(ix,1); ex=d(ix,2)*1e6;
assert(max(abs(t-(0:n-1)'*h))<h/10&&all(isfinite([t;y;ex]))&&all(ex>=0)&&any(ex(2:end)>0),'Invalid nominal grid or execution data.');
ref=reference(cfg.kind,t); err=y-ref; data=table(t,y,ref,err,ex);
info.status='CAPTURED_WITHOUT_TIMESTAMP'; info.samples=n;
info.normalized_rmse_pct=100*norm(err)/norm(ref); info.max_abs_error=max(abs(err));
info.execution_mean_us=mean(ex(2:end)); info.execution_max_us=max(ex(2:end)); info.execution_over_nominal_count=sum(ex(2:end)>cfg.step_us);
if item.timestamp
    stamp=d(ix,3); data.stamp=stamp; dt=diff(stamp)*1e6; info.status='INVALID_TIMESTAMP';
    if all(isfinite(dt))&&all(dt>0)
        mm=median(dt); jj=sort(abs(dt-mm));
        info.status='TARGET_RATE_MISMATCH'; info.actual_interval_mean_us=mean(dt);
        info.actual_interval_median_us=mm; info.actual_interval_min_us=min(dt); info.actual_interval_max_us=max(dt);
        info.centered_jitter_p99_us=jj(ceil(.99*numel(jj)));
        info.within_10pct_count=sum(abs(dt-cfg.step_us)<=.1*cfg.step_us);
        if abs(mm-cfg.step_us)<=.05*cfg.step_us&&info.within_10pct_count>=.95*numel(dt)
            info.status='TARGET_RATE_MATCH_SHORT_RUN';
        end
    end
end
writetable(data,fullfile(folder,'Analysis_Window.csv'));
end

function out=reference(kind,t)
switch upper(kind)
 case 'SINE', out=sin(2*pi*50*t);
 case 'RC', out=1-exp(-1000*t);
 case 'RL', out=.1*(1-exp(-1000*t));
 case 'RLC', w=sqrt(1e7-250000); out=1-exp(-500*t).*(cos(w*t)+500/w*sin(w*t));
 otherwise, error('Unknown experiment.');
end
end
function q=selectModel(cfg,args)
if isempty(args), variant=cfg.models(1).variant;else,variant=char(args{1});end
ids={cfg.models.variant}; k=find(strcmpi(ids,variant),1);
assert(~isempty(k),'Unknown variant. Available: %s',strjoin(ids,', ')); q=cfg.models(k);
end
function s=current(key,root)
assert(isappdata(0,key),'Open this experiment first.');
s=getappdata(0,key); assert(strcmpi(s.root,root),'This MATLAB session is running a different DPC package.');
end
function f=newFolder(root,variant)
dir0=fullfile(root,'results'); if ~isfolder(dir0),mkdir(dir0);end
[~,token]=fileparts(tempname);
f=fullfile(dir0,[variant '_' datestr(now,'yyyymmdd_HHMMSS') '_' token]);
assert(~isfolder(f)); mkdir(f);
end
function f=snapshotDir(root,tag)
[~,token]=fileparts(tempname); f=fullfile(root,[tag '_' token]); mkdir(f);
end
function writeText(f,s)
h=fopen(f,'wt','n','UTF-8'); assert(h>=0,'Unable to write %s',f); clean=onCleanup(@()fclose(h)); fprintf(h,'%s\n',s);
end
function s=utcNow()
s=char(datetime('now','TimeZone','UTC','Format',"yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"));
end
