"""Verify release pack labels against project.yml, not documentation."""
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    tmp=Path(tmp)
    repo=tmp/"repo"
    shutil.copytree(ROOT,repo,ignore=shutil.ignore_patterns("__pycache__"))
    (repo/"docs/ITERATIONS.md").open("a").write("\nReferencia histórica v999\n")
    result=subprocess.run(["bash","scripts/pack_zip.sh"],cwd=repo,capture_output=True,text=True)
    assert result.returncode==0,result.stderr
    assert (tmp/"golf-caddy-ios-v32.zip").exists()
    result=subprocess.run(["bash","scripts/pack_zip.sh","v999"],cwd=repo,capture_output=True,text=True)
    assert result.returncode!=0
    p=repo/"project.yml"
    p.write_text(p.read_text()+'\nCURRENT_PROJECT_VERSION: "28"\n')
    assert subprocess.run(["python3","scripts/release_version.py"],cwd=repo,capture_output=True).returncode!=0
print("Release iOS: actual build version, historical references ignored, inconsistent build/ZIP refused: OK")
