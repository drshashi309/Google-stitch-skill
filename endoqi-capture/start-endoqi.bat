@echo off
REM Starts EndoQI Capture on http://localhost:8765 (needs Python 3). Keep this window open while using the app.
cd /d "%~dp0"
start "" http://localhost:8765/index.html
python -m http.server 8765 --bind 127.0.0.1 || py -m http.server 8765 --bind 127.0.0.1
