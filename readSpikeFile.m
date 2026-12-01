function [chanList, fileHdr] = readSpikeFile(file, chans)
%
%   readSpikeFile = reads the file header and channel headers of a CED
%   Spike2 .smr (SON32) file without needing the CED SON library.
%
%   chanList = readSpikeFile(file, chans)
%       file  - path to .smr file
%       chans - vector of channel numbers to return ([] = all used channels)
%
%   chanList is a struct array with one entry per used channel:
%       number, kind, kindName, title, comment, units, firstBlock, lastBlock,
%       blocks, nExtra, lChanDvd, scale, offset, initLow, idealRate,
%       sampleInterval (s; waveform channels only), samplerate (Hz)
%
%   fileHdr holds the file-level header (tick length in seconds, etc.) and
%   is used by importSpike.m.
%
%   Recreated for floccularSystemAnalyses, November 2026
% *************************************************************************

fid = fopen(file, 'r', 'ieee-le');
if fid < 0
    error('readSpikeFile:open', 'Could not open %s', file);
end
closer = onCleanup(@() fclose(fid));

% Check this is a 32-bit Spike2 file (.smr). These start with the text
% '(C) CED 87' at byte 2. 64-bit .smrx files use a different layout.
fseek(fid, 2, 'bof');
sig = fread(fid, 10, 'uint8=>char')';
[~, ~, ext] = fileparts(file);
if ~strcmp(sig, '(C) CED 87')
    if strcmpi(ext, '.smrx')
        error('readSpikeFile:smrx', ['%s is a 64-bit .smrx file, which this reader does not support.\n' ...
            'In Spike2, open it and use File > Save As with the 32-bit .smr file type, then run on the .smr.'], file);
    else
        error('readSpikeFile:format', '%s is not a 32-bit Spike2 .smr file.', file);
    end
end

%% File header
fileHdr = struct();
fileHdr.file       = file;
fileHdr.systemID   = readAt(fid, 0,  'int16');
fileHdr.usPerTime  = readAt(fid, 20, 'int16');
fileHdr.timePerADC = readAt(fid, 22, 'int16');
fileHdr.channels   = readAt(fid, 30, 'int16');
fileHdr.chanSize   = readAt(fid, 32, 'int16');
fileHdr.maxFTime   = readAt(fid, 40, 'int32');
if fileHdr.systemID >= 6
    fileHdr.dTimeBase = readAt(fid, 44, 'float64');
else
    fileHdr.dTimeBase = 1e-6;
end
fileHdr.tick     = double(fileHdr.usPerTime) * fileHdr.dTimeBase;     % seconds per clock tick
fileHdr.duration = double(fileHdr.maxFTime) * fileHdr.tick;           % seconds

kindNames = {'Adc','EventFall','EventRise','EventBoth','Marker', ...
             'AdcMark','RealMark','TextMark','RealWave'};

if nargin < 2 || isempty(chans)
    chans = 1:fileHdr.channels;
end

%% Channel headers (140 bytes each, starting at byte 512)
chanList = struct([]);
for c = chans(:)'
    base = 512 + 140*(c-1);
    kind = readAt(fid, base+122, 'uint8');
    if kind == 0 || kind > numel(kindNames)
        continue                                                     % unused channel
    end

    ch = struct();
    ch.number     = c;
    ch.kind       = kind;
    ch.kindName   = kindNames{kind};
    ch.title      = readPascal(fid, base+108, 9);
    ch.comment    = readPascal(fid, base+26, 71);
    ch.firstBlock = readAt(fid, base+6,  'int32');
    ch.lastBlock  = readAt(fid, base+10, 'int32');
    ch.blocks     = readAt(fid, base+14, 'uint16');
    ch.nExtra     = readAt(fid, base+16, 'int16');
    ch.lChanDvd   = readAt(fid, base+102, 'int32');
    ch.idealRate  = readAt(fid, base+118, 'float32');
    ch.scale      = 1;
    ch.offset     = 0;
    ch.units      = '';
    ch.initLow    = NaN;

    switch kind
        case {1, 6, 9}                                               % waveform channels
            ch.scale  = readAt(fid, base+124, 'float32');
            ch.offset = readAt(fid, base+128, 'float32');
            ch.units  = readPascal(fid, base+132, 5);
            if fileHdr.systemID >= 6
                ch.sampleInterval = double(ch.lChanDvd) * fileHdr.tick;
            else
                ch.sampleInterval = double(ch.lChanDvd) * double(fileHdr.usPerTime) * ...
                                    double(fileHdr.timePerADC) * 1e-6;
            end
            ch.samplerate = 1 / ch.sampleInterval;
        case 4                                                       % EventBoth (level)
            ch.initLow = readAt(fid, base+124, 'uint8');             % 1 = starts low, so first edge is rising
            ch.sampleInterval = NaN;
            ch.samplerate = ch.idealRate;
        otherwise
            ch.sampleInterval = NaN;
            ch.samplerate = ch.idealRate;
    end

    if isempty(chanList)
        chanList = ch;
    else
        chanList(end+1) = ch; %#ok<AGROW>
    end
end
end

%% Helpers
function v = readAt(fid, pos, prec)
fseek(fid, pos, 'bof');
v = double(fread(fid, 1, prec));
end

function s = readPascal(fid, pos, maxLen)
fseek(fid, pos, 'bof');
n = fread(fid, 1, 'uint8');
s = fread(fid, maxLen, 'uint8=>char')';
s = strtrim(s(1:min([n, maxLen, numel(s)])));
end
