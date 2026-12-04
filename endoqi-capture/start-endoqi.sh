#!/bin/sh
# Starts EndoQI Capture on http://localhost:8765 (needs Python 3). Keep this window open while using the app.
cd "$(dirname "$0")"
python3 serve.py
