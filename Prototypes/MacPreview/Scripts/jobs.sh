#!/bin/bash
# Keep source builds usable on smaller and busy Macs. This tuning only
# affects compiler workers. Inference has its own hardware and pressure checks.
jobs="${AGENTHUB_BUILD_JOBS:-2}"
case "$jobs" in
    [1-9]|1[0-6]) ;;
    *) echo "Set AGENTHUB_BUILD_JOBS to a number from 1 to 16." >&2; exit 64 ;;
esac
