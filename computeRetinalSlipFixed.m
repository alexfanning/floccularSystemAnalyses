function [stimuli] = computeRetinalSlipFixed(stimuli,eyeTraces)
%
%   Computes raw and desaccaded retinal slip with a fixed sign convention:
%
%       retinal slip = drum velocity - (turntable velocity + eye velocity)
%
%   i.e. image velocity on the retina, with all three signals in the same
%   (world) frame. With a perfect VOR the eye moves opposite the head, so
%   in VOR dark (drum still) slip = -(head + eye) is small.
%
%   Replaces computeRetinalSlip.m, which chose sign flips from the sign of
%   drum/turntable velocity at a single sample and could invert the eye
%   relative to the stimuli. Here the signs must instead be set correctly
%   when the data are loaded (params.test.flipTtable, params.eye.flipEye
%   in analysisVOR.m).
%
% *************************************************************************

stimuli(2).rawRslip  = stimuli(2).drumVel(:) - (stimuli(2).ttableVel(:) + eyeTraces(2).rawVel(:));
stimuli(2).filtRslip = stimuli(2).drumVel(:) - (stimuli(2).ttableVel(:) + eyeTraces(2).filtVel(:));
end
