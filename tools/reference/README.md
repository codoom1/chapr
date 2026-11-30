# Frozen numerical regression fixtures

These synthetic prediction outputs were captured during the initial package
validation and compared with the original CHAP-to-R implementation on CPU
using Torch 0.17.0, with agreement within 1e-6. They use the exact input signals
constructed in tools/test-models.R and the checksum-pinned hip and wrist models.

The crossday fixtures preserve the validated 84-window wrist sequence split
across midnight. These fixtures let the standalone package test numerical
regressions without requiring the original project or participant data.
