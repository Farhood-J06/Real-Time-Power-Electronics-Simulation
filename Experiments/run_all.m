function reports=run_all(mode,ids)
% RUN_ALL Execute the complete suite or selected test IDs in order.
% From Experiments, run_all('offline') or run_all('all',[5 10]).
% No path edits. Stops on error and leaves previously saved batches intact.
clc;
if nargin<1, mode='offline'; end
mode=validatestring(mode,{'offline','rt','jitter','all'});
tests={
    1, 'Test_01_Sine_100us', 'Test01_Sine_Auto';
    3, 'Test_03_RC_100us', 'Test03_RC_Auto';
    4, 'Test_04_RL_100us', 'Test04_RL_Auto';
    5, 'Test_05_RLC_100us', 'Test05_RLC_Auto';
    6, 'Test_06_Buck_100us', 'Test06_Buck_Auto';
    7, 'Test_07_Boost_100us', 'Test07_Boost_Auto';
    8, 'Test_08_BuckBoost_100us', 'Test08_BuckBoost_Auto';
    9, 'Test_09_Inverter_100us', 'Test09_Inverter_Auto';
    10, 'Test_10_ThreePhase_100us', 'Test10_ThreePhase_Auto';
    11, 'Test_11_PQ_100us', 'Test11_PQ_Auto';
    12, 'Test_12_DPC_100us', 'Test12_DPC_Auto';
    13, 'Test_13_DPC_Delay_100us', 'Test13_DPC_Delay_Auto';
};
available=[tests{:,1}];
if nargin<2, ids=available; end
assert(isnumeric(ids) && isvector(ids) && ~isempty(ids) && all(ismember(ids,available)), ...
    'Use a vector of included test IDs, e.g. [5 10]. Test 02 is excluded.');
here=fileparts(mfilename('fullpath'));
original=pwd; restore=onCleanup(@()cd(original));
reports=cell(numel(ids),1);
% Check every requested folder before starting the first simulation.
for k=1:numel(ids)
    j=find(available==ids(k),1);
    folder=fullfile(here,tests{j,2});
    assert(isfile(fullfile(folder,[tests{j,3} '.m'])) && isfolder(fullfile(folder,'templates')), ...
        'Incomplete folder: %s. For a single test, run its local entry point.',folder);
end
for k=1:numel(ids)
    j=find(available==ids(k),1);
    name=tests{j,3}; folder=fullfile(here,tests{j,2});
    cd(folder);
    assert(strcmpi(which(name),fullfile(folder,[name '.m'])), ...
        'Unexpected MATLAB path resolution for %s. Check which -all.',name);
    if k>1 && ~strcmp(mode,'offline'), pause(2); end
    reports{k}=feval(name,mode);
    assert(isfile(reports{k}),'Summary missing for test %02d.',ids(k));
end
cd(original);
clc;
fprintf('Farhood DPC / Alborz HIL Lab | %s | %d completed tests\n',upper(mode),numel(ids));
for k=1:numel(ids)
    fprintf('Test %02d | %s\n',ids(k),reports{k});
end
if numel(ids)<=2
    for k=1:numel(ids), fprintf('\n%s\n',fileread(reports{k})); end
end
end
