"""Run preview integration while hashing original and fixture assets."""
import hashlib
import json
import subprocess
from pathlib import Path

project = Path(__file__).resolve().parent.parent
assets = [
    Path('/Users/yanjun/文档/PaperStudio/PaperAssets/Godot/asset-workshop-2/assets/subcomponent.png'),
    Path('/Users/yanjun/文档/PaperStudio/PaperAssets/Godot/asset-workshop-2/character.tscn'),
    project / 'tests/fixtures/subcomponent.png',
    project / 'tests/fixtures/workshop_fixture.tscn',
]
def hashes():
    return {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in assets}
before = hashes()
run = subprocess.run(['/Applications/Godot.app/Contents/MacOS/Godot', '--headless', '--path', str(project), '--script', 'res://tests/test_editor_integration.gd'], text=True, capture_output=True)
after = hashes()
result = {'before': before, 'after': after, 'unchanged': before == after, 'exit_code': run.returncode, 'stdout': run.stdout, 'stderr': run.stderr}
(project / 'tests/output/protection_report.json').write_text(json.dumps(result, indent=2, ensure_ascii=False))
print(run.stdout)
print(run.stderr)
print('Assets unchanged:', result['unchanged'])
raise SystemExit(0 if result['unchanged'] and run.returncode == 0 and 'SCRIPT ERROR' not in run.stderr and 'ERROR:' not in run.stderr else 1)
