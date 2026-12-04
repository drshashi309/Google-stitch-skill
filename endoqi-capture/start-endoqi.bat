@echo off
REM Starts EndoQI Capture on http://localhost:8765 (needs Python 3). Keep this window open while using the app.
cd /d "%~dp0"
python serve.py || py serve.py
