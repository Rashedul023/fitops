import os
import sys
from pathlib import Path

# make "import app" work when pytest runs from the service folder
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

# tests need a secret before the app is imported (test value only, never used outside tests)
os.environ.setdefault("JWT_SECRET", "test-only-secret-at-least-32-characters-long")