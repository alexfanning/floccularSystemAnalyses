%%  Analysis of stimuli and eye behavior (no fluorescence)
%
%   Eye-only version of analysis.m for Spike2 .smr files without fiber
%   photometry. Extracts turntable, drum and eye data and sorts them by the
%   keyboard markers into VOR-dark tests (vord), training blocks (visual)
%   and no-stimulus gaps (gap).
%
%   Differences from analysis.m:
%     - no .csv / calcium steps
%     - eye scaling factor is entered manually (scaleEyePos skipped)
%     - TTL times are rounded to whole samples before use as indices
%     - uses plotCycAvgsBehavior.m, write2excelBehavior.m and
%       computeRetinalSlipFixed.m (fixed sign convention)
%
%   Needs importSpike.m and readSpikeFile.m (32-bit .smr only).

clear
params.test = {}; params.eye = {};

% Set variables for germane analyses
params.test.protocol = 0;                   % 0 = default keystroke protocol
params.test.condition = 1;                  % 0 gain down, 1 gain up or x1 vor, 2 OKR, 3 VORD, 4 alt x2x0
params.test.frequency = 1;                  % Frequency of stimuli (Hz)
params.test.fr = 1000;                      % Sampling rate (Hz)
params.eye.saccadeThresh = 500;             % Eye velocity MSE threshold for saccades (linear regression desaccading)
params.eye.presac = 50;                     % Points removed before each saccade
params.eye.postsac = 50;                    % Points removed after each saccade

params.test.expSubType = 0;                 % 0 = default analysis
params.eye.desacMethod = 1;                 % 1 = median absolute deviation (MAD) desaccading
params.test.sinesFitting = 0;               % 0 = sines-fit, 1 = skip
params.eye.minDataLength = 250;             % Minimum continuous datapoints kept
params.eye.goodCycMin = 0;                  % Minimum good cycles per block for cycle-average
params.test.nextCycleTime = 0;
params.calcium.desacCalcium = 0;            % Kept only because some shared functions check it
params.test.numConditions = 3;              % vord, visual (training), gap
params.eye.madMultipliers = {};
params.eye.madMultipliers.visual = 5;
params.eye.madMultipliers.vord = 5;
params.eye.madMultipliers.gap = 5;
params.eye.sacLength = 500;
params.eye.neighborThresh = 200;
params.eye.isUsingSaccades = false;

params.plot.master = 0;
if params.plot.master == 0
    params.plot.eyeArtifact = 1;
    params.plot.minDataCheck = 1;
    params.plot.minSegLengths = 1;
    params.plot.cycAvg = 1;
    params.plot.sinesFitting = 1;
    params.plot.eyeGain = 1;
    params.plot.phase = 1;
    params.plot.prePost = 1;
end

%%  Pick the Spike2 file

disp('Grab .smr file')
[fileName, filePath] = uigetfile({'*.smr;*.smrx','Spike2 files (*.smr, *.smrx)'});
if isequal(fileName, 0)
    error('No file selected.')
end
cd(filePath)
params.test.file = fileName;

%%  Extract stimuli data

[rawData,params.test.dataSubset] = importDatObject(params.test.file,0);

stimuliVectors(1).drumPos = rawData(1,params.test.dataSubset(3)).data;                                     % drum position
stimuliVectors(1).drumVel = smooth([diff(smooth(stimuliVectors(1).drumPos,50)); 0],50) * params.test.fr;   % drum velocity
% Turntable sign: analysis.m always multiplied the turntable by -1 because
% the sign wasn't flipped properly during acquisition on the d019/d241a
% rigs. Leave this false when the Spike2 file already has the correct sign
% (drum and turntable opposite for gain up, in phase for gain down).
params.test.flipTtable = false;
ttableSign = 1 - 2*params.test.flipTtable;                                                                 % -1 if flipping, otherwise 1
stimuliVectors(1).ttablePos = rawData(1,params.test.dataSubset(2)).data * ttableSign;                      % turntable position
stimuliVectors(1).ttableVel = rawData(1,params.test.dataSubset(1)).data * ttableSign;                      % turntable velocity

stimuli = struct();
if ~isnan(params.test.dataSubset(6))
    stimuli.drumLED = round([rawData(1,params.test.dataSubset(6)).data rawData(1,params.test.dataSubset(7)).data]*params.test.fr);   % shutter on/off (samples)
else
    stimuli.drumLED = [];
end
if ~isnan(params.test.dataSubset(8))
    stimuli.fpTTL = round([rawData(1,params.test.dataSubset(8)).data rawData(1,params.test.dataSubset(9)).data]*params.test.fr);     % recording start/end (samples)
    if isnan(stimuli.fpTTL(end,2))
        stimuli.fpTTL(end,2) = length(stimuliVectors(1).ttableVel);
    end
else
    stimuli.fpTTL = [];
end

%%  Eye position, scaled by a manually entered factor
% Enter which eye channel to use (1 = hepos1, Spike2 ch 5; 2 = hepos2, ch 6)
% and its scaling factor.

params.eye.cali = {};
params.eye.cali.chan = input('Eye channel to use (1 = hepos1, 2 = hepos2): ');
while ~ismember(params.eye.cali.chan, [1 2])
    params.eye.cali.chan = input('Please enter 1 or 2: ');
end
params.eye.cali.sf = input(sprintf('Scaling factor for eye channel %d: ', params.eye.cali.chan));

eyeSubsetIdx = [4 5];                                                         % positions of hepos1/hepos2 in dataSubset
eyeVectors(1).rawPos = rawData(1,params.test.dataSubset(eyeSubsetIdx(params.eye.cali.chan))).data * params.eye.cali.sf;

% Eye sign: set true if, in VOR dark, eye velocity comes out in phase with
% turntable velocity (it should be opposite). See the check printed after
% the cycle averages.
params.eye.flipEye = false;
if params.eye.flipEye
    eyeVectors(1).rawPos = -eyeVectors(1).rawPos;
end
eyeVectors(1).rawPos = detrend(eyeVectors(1).rawPos);                         % remove best straight-line fit

%%  Find start and end times for all test segments

[segmentTimes,stimuli] = startStopTimes(rawData,params.test.dataSubset,params,stimuli,0);

%%  Number of blocks per condition and block lengths

[params] = expParams(params,segmentTimes);

%%  Remove high-frequency artifact and desaccade

eyeVectors(1).filtPos = removeTransients(eyeVectors(1).rawPos)';
[params,eyeVectors] = desaccading(eyeVectors,params,stimuliVectors);

%%  Keep only the experimental part of the record

% Start/end of the recording in samples, from the last FP TTL on/off pair.
% If either edge is missing (NaN) or out of range, fall back to the first
% gap start (what segmenting.m uses as time zero) and the end of the record.
nSamp = numel(eyeVectors(1).rawPos);
recStart = NaN; recEnd = NaN;
if ~isempty(stimuli(1).fpTTL)
    recStart = stimuli(1).fpTTL(end,1);
    recEnd   = stimuli(1).fpTTL(end,end);
end
if isnan(recStart) || recStart < 1
    recStart = segmentTimes(1).gap(1);
end
if isnan(recEnd) || recEnd > nSamp || recEnd <= recStart
    recEnd = nSamp;
end
fprintf('Using samples %d to %d (%.1f to %.1f s)\n', recStart, recEnd, recStart/params.test.fr, recEnd/params.test.fr);

eyeVectors(2) = structfun(@(x) x(recStart:recEnd),eyeVectors,'UniformOutput',false);
stimuliVectors(2) = structfun(@(x) x(recStart:recEnd),stimuliVectors,'UniformOutput',false);

%%  Retinal slip

stimuliVectors = computeRetinalSlipFixed(stimuliVectors,eyeVectors);

%%  Segment data into blocks by test condition

[eyeMat,eyeVectors] = segmenting(eyeVectors,segmentTimes,params,2);
[stimuliMat,stimuliVectors] = segmenting(stimuliVectors,segmentTimes,params,3);

%%  MAD desaccading

[eyeVectors,eyeMat,params] = madDesaccade(eyeVectors,eyeMat,params,'MAD desaccading eye vel.');

%%  Recalculate retinal slip with MAD-desaccaded eye

stimuliVectors = computeRetinalSlipFixed(stimuliVectors,eyeVectors);
[stimuliMat,stimuliVectors] = segmenting(stimuliVectors,segmentTimes,params,3);

%%  Remove discontinuous data and blocks with too few good cycles

[eyeVectors,eyeMat] = nonconDataRemoval(eyeVectors,eyeMat,params);
[eyeMat,eyeVectors,stimuliMat,stimuliVectors] = minCycles(eyeMat,eyeVectors,stimuliMat,stimuliVectors,params);

%%  Cycle averages per block and across the record

eye = {};
eye = cycAvg(eyeMat,eye,params,2);
stimuli = cycAvg(stimuliMat,stimuli,params,3);

plotCycAvgsBehavior(eye,stimuli,params)

%%  Sign check: VOR-dark eye velocity should be opposite turntable velocity

eyeAvg = eye.cycAvgs(4).vel.vord(:);
headAvg = stimuli.cycAvgs(2).ttableVel.vord(:);
ok = ~isnan(eyeAvg) & ~isnan(headAvg);
if any(ok)
    rMat = corrcoef(eyeAvg(ok), headAvg(ok));
    fprintf('VOR-dark eye vs turntable: r = %.2f, amplitude ratio = %.2f\n', rMat(1,2), std(eyeAvg(ok))/std(headAvg(ok)));
    if rMat(1,2) > 0
        warning(['Eye velocity is in phase with turntable velocity in VOR dark. ' ...
            'Eye or turntable sign is probably inverted: set params.eye.flipEye or params.test.flipTtable.'])
    end
end

%%  Sines-fitting

if params.test.sinesFitting == 0
    [eye] = sinesFit(eye,params,2);
    [stimuli] = sinesFit(stimuli,params,3);
end

%%  Peak amplitudes and indices, then export

[eye] = peakAmps(eye,params,2);
[stimuli] = peakAmps(stimuli,params,3);

write2excelBehavior(params,eye,stimuli);

eyeVectors(1).type = 'Entire record vector';
stimuliVectors(1).type = 'Entire record vector';
eyeVectors(2).type = 'RunExpt data (extraneous removed)';
stimuliVectors(2).type = 'RunExpt data (extraneous removed)';
