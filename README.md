# floccularSystemAnalyses

MATLAB and Python analyses for behavioral and neurophysiological data from the cerebellar floccular system, including fiber photometry, eye tracking, and computational modeling of oculomotor learning.

## Overview

This repository contains the analysis pipelines used to study how the cerebellar flocculus encodes and learns from visual and non-visual inputs during oculomotor behavior. The code supports analysis of population-level calcium signals from Purkinje cells recorded via fiber photometry in freely moving mice, eye movement kinematics from magnetic search coil recordings, and behavioral quantification of optokinetic and vestibulo-ocular reflex learning.

The computational modeling component implements an original model of cerebellar flocculus function derived from first principles, linking single-cell climbing fiber dynamics to population-level sensorimotor encoding.

## Contents

### Fiber Photometry Analysis
- Preprocessing and detrending of GCaMP fluorescence signals
- Trial-averaged response computation aligned to behavioral events
- Comparison of calcium responses to visual (retinal slip) and non-visual input conditions
- Population-level signal quantification across recording sessions

### Eye Tracking Analysis
- Calibration algorithms integrating simultaneous video and magnetic coil signals
- Eye velocity and position extraction from raw magnetic coil data
- Quantification of optokinetic reflex (OKR) and vestibulo-ocular reflex (VOR) gain and phase
- Learning curve analysis across paired training sessions

### Behavioral Analysis
- Visual stimulus prediction behavioral paradigm analysis
- Trial classification by stimulus type and behavioral outcome
- Group-level performance statistics

### Computational Modeling
- Implementation of cerebellar flocculus circuit model
- Parameter fitting to population calcium response data
- Simulation of sensorimotor encoding under different input conditions

## Requirements

- MATLAB R2018a or later
- Python 3.7+ (NumPy, SciPy, Matplotlib)
- Signal Processing Toolbox (MATLAB)

## Related Publications

**Fanning A**, Shakhawat A, Raymond J. Population calcium responses of Purkinje cells in the oculomotor cerebellum driven by non-visual input. *Journal of Neurophysiology*, 2021;126(4):1391–1402.

Shim HG, **Fanning AS**, Raymond JL. Flexible Coupling of Synaptic and Intrinsic Plasticity in a Cerebellar Circuit. *Journal of Neuroscience*, 2026.
