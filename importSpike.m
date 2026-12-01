function [data, dataDrumVel, dataDrumPos, dataChairVel, dataChairPos] = importSpike(file, chans)
%
%   importSpike = imports channels from a CED Spike2 .smr (SON32) file into
%   a struct array with the fields used by importDatObject.m and analysis.m.
%   Does not need the CED SON library.
%
%   [data,dataDrumVel,dataDrumPos,dataChairVel,dataChairPos] = importSpike(file,chans)
%       file  - path to .smr file
%       chans - channel numbers to import ([] = all)
%
%   Each element of data has fields:
%       chanval    - Spike2 channel number
%       chanlabel  - channel title
%       data       - column vector of values
%       samplerate - sampling rate (Hz)
%       tstart     - time of first sample/event (s)
%       tend       - time of last sample/event (s)
%       units      - units string
%       kind       - Spike2 channel type
%
%   How each channel type is stored:
%     Waveform (Adc, RealWave): data = scaled samples. Sample i is at time
%         (i-1)/samplerate, so index = time*fr + 1. Gaps between blocks
%         are NaN.
%     EventBoth (TTL level channels): TWO consecutive entries with the same
%         chanval. The first holds rising-edge times (s) and the second
%         falling-edge times (s), both NaN-padded to equal length. That is
%         why importDatObject indexes e.g. LEDidxs(1) and LEDidxs(2).
%     EventRise / EventFall: one entry of event times (s).
%     Marker / TextMark (e.g. Keyboard, ch 31): data = times (s), and
%         samplerate = Nx1 char array of marker codes. startStopTimes.m
%         reads the keystrokes from .samplerate.
%
%   dataDrumVel/dataDrumPos/dataChairVel/dataChairPos are the waveform
%   vectors from channels 7/3/8/4 ([] if absent). They are only used by
%   importDatObject when version ~= 0.
%
%   Recreated for floccularSystemAnalyses, November 2026
% *************************************************************************

if nargin < 2
    chans = [];
end
[chanList, fh] = readSpikeFile(file, chans);

fid = fopen(file, 'r', 'ieee-le');
if fid < 0
    error('importSpike:open', 'Could not open %s', file);
end
closer = onCleanup(@() fclose(fid));

data = struct('chanval',{},'chanlabel',{},'data',{},'samplerate',{}, ...
              'tstart',{},'tend',{},'units',{},'kind',{});

for c = 1:numel(chanList)
    ch = chanList(c);
    switch ch.kind

        case {1, 9}                                                  % Adc / RealWave
            v = readWave(fid, fh, ch);
            data(end+1) = makeEntry(ch, ch.title, v, ch.samplerate, ...
                0, (numel(v)-1)*ch.sampleInterval, ch.units);         %#ok<AGROW>

        case {2, 3}                                                  % EventFall / EventRise
            t = readEvents(fid, fh, ch);
            data(end+1) = makeEntry(ch, ch.title, t, ch.samplerate, ...
                firstOr(t), lastOr(t), 's');                          %#ok<AGROW>

        case 4                                                       % EventBoth (level)
            t = readEvents(fid, fh, ch);
            if ch.initLow == 1                                       % starts low, so first edge rises
                rise = t(1:2:end); fall = t(2:2:end);
            else                                                     % starts high, so first edge falls
                fall = t(1:2:end); rise = t(2:2:end);
            end
            n = max(numel(rise), numel(fall));
            rise(end+1:n, 1) = NaN;
            fall(end+1:n, 1) = NaN;
            data(end+1) = makeEntry(ch, [ch.title ' (rise)'], rise, ch.samplerate, ...
                firstOr(rise), lastOr(rise), 's');                    %#ok<AGROW>
            data(end+1) = makeEntry(ch, [ch.title ' (fall)'], fall, ch.samplerate, ...
                firstOr(fall), lastOr(fall), 's');                    %#ok<AGROW>

        case {5, 6, 7, 8}                                            % Marker-type channels
            [t, codes] = readMarkers(fid, fh, ch);
            data(end+1) = makeEntry(ch, ch.title, t, codes, ...
                firstOr(t), lastOr(t), 's');                          %#ok<AGROW>
    end
end

% Stimulus vectors returned separately (used only for version ~= 0 rigs)
vals = [data.chanval];
dataDrumVel  = getWave(data, vals, 7);
dataDrumPos  = getWave(data, vals, 3);
dataChairVel = getWave(data, vals, 8);
dataChairPos = getWave(data, vals, 4);
end

%% ---------------------------------------------------------------- readers

function v = readWave(fid, fh, ch)
% Walk the block chain and place samples on a common time grid
starts = []; segs = {};
pos = ch.firstBlock;
while pos > 0
    [succ, st, items] = readBlockHeader(fid, pos);
    if ch.kind == 1
        s = double(fread(fid, items, 'int16'));
        s = s * ch.scale / 6553.6 + ch.offset;                       % SON int16 -> real units
    else
        s = double(fread(fid, items, 'float32'));
    end
    starts(end+1) = round(st * fh.tick / ch.sampleInterval) + 1;    %#ok<AGROW>
    segs{end+1} = s;                                                 %#ok<AGROW>
    pos = succ;
end
if isempty(segs)
    v = [];
    return
end
lens = cellfun(@numel, segs);
v = NaN(max(starts + lens - 1), 1);
for b = 1:numel(segs)
    v(starts(b):starts(b)+lens(b)-1) = segs{b};
end
end

function t = readEvents(fid, fh, ch)
t = [];
pos = ch.firstBlock;
while pos > 0
    [succ, ~, items] = readBlockHeader(fid, pos);
    t = [t; double(fread(fid, items, 'int32'))];                     %#ok<AGROW>
    pos = succ;
end
t = t * fh.tick;
end

function [t, codes] = readMarkers(fid, fh, ch)
% Each item: int32 time + 4 marker bytes + nExtra bytes (for AdcMark etc.)
recLen = 8 + max(double(ch.nExtra), 0);
t = []; codes = char(zeros(0,1));
pos = ch.firstBlock;
while pos > 0
    [succ, ~, items] = readBlockHeader(fid, pos);
    B = fread(fid, [recLen, items], 'uint8=>uint8');
    if ~isempty(B)
        tt = typecast(reshape(B(1:4,:), [], 1), 'int32');
        t = [t; double(tt)];                                         %#ok<AGROW>
        codes = [codes; char(B(5,:))'];                              %#ok<AGROW>
    end
    pos = succ;
end
t = t * fh.tick;
end

function [succ, startTime, items] = readBlockHeader(fid, pos)
% 20-byte block header: pred, succ, startTime, endTime (int32), chan, items (int16)
fseek(fid, pos, 'bof');
h = fread(fid, 4, 'int32');
fread(fid, 1, 'int16');                                              % channel number (unused)
items = double(fread(fid, 1, 'uint16'));
succ = h(2);
startTime = h(3);
end

%% ---------------------------------------------------------------- utils

function e = makeEntry(ch, label, d, sr, t0, t1, units)
e = struct('chanval', ch.number, 'chanlabel', label, 'data', d, ...
           'samplerate', sr, 'tstart', t0, 'tend', t1, 'units', units, ...
           'kind', ch.kindName);
end

function w = getWave(data, vals, chanNum)
i = find(vals == chanNum, 1);
if isempty(i)
    w = [];
else
    w = data(i).data;
end
end

function x = firstOr(v)
if isempty(v), x = NaN; else, x = v(1); end
end

function x = lastOr(v)
if isempty(v), x = NaN; else, x = v(end); end
end
