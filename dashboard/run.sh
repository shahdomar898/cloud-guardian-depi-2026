#!/usr/bin/env bash
# Run the compliance dashboard locally (no AWS needed).
# Then open http://localhost:8090
# DASHBOARD_SAMPLE=1 forces sample data (no AWS calls).
cd "$(dirname "$0")"
pip install -q -r requirements.txt
uvicorn app:app --port 8090
