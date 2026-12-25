"""Allow only the local public key through to the simulator build."""
import json
from pathlib import Path
import re
import sys

status = json.load(sys.stdin)
key = status.get('PUBLISHABLE_KEY','')
if (status.get('API_URL') not in ['http://127.0.0.1:54321','http://localhost:54321']
        or not re.fullmatch('sb_publishable_[a-zA-Z0-9_-]{12,}', key)):
    sys.exit('No recognized local public configuration. No app settings changed.')
target = Path(sys.argv[1])
marker = '// Generated for the local simulator by Awdah'
if target.is_symlink() or (target.exists() and not target.read_text().startswith(marker+'\n')):
    sys.exit('Existing developer overrides preserved. Choose another output file.')
target.write_text(f'{marker}\nAWDAH_PROJECT_REF = local\nAWDAH_PUBLISHABLE_KEY = {key}\n')
print('Local test server connected to the simulator Debug configuration.')
