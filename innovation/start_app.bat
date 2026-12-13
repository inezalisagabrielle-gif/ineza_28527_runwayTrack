@echo off
cd /d "%~dp0"
echo Starting the app at http://localhost:8501
echo Keep this window open while you use it.
uv run --no-project --python 3.13 --with-requirements requirements.txt streamlit run app.py --server.address localhost --server.port 8501 --browser.gatherUsageStats false
pause
