#!/bin/sh
python3 - << 'PYEOF'
import json, os
cfg = json.load(open('config.json'))
cfg['host'] = '0.0.0.0'
cfg['port'] = int(os.environ.get('PORT', '8001'))
json.dump(cfg, open('config.json', 'w'), indent=4)
PYEOF
exec python3 api_server.py
