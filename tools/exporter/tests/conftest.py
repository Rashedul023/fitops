import sys
from pathlib import Path

# make "import exporter" work when pytest runs from tools/exporter
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
