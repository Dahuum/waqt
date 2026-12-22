"""Set or verify Awdah's public support address in the app and both public pages."""
from pathlib import Path
import argparse
import plistlib
import re

root = Path(__file__).resolve().parents[1]
plist = root / 'App/Info.plist'
marker = '<!-- support-email -->'
pages = {
    'SUPPORT.md': (
        "Email [{email}](mailto:{email}) for help, feedback, corrections or privacy requests. "
        "You can also open **Today → How it works → Contact support** or "
        "**Salat → Settings → Contact support**. Choose a topic and tap **Write email**. "
        "If you use webmail, copy the address instead. No GitHub account is needed."
    ),
    'PRIVACY.md': (
        "Email [{email}](mailto:{email}) with privacy questions or to request deletion of previous support correspondence. "
        "Choosing **Write email** opens your email app with a recipient and subject. Awdah attaches nothing. "
        "If you send a message, the support team receives your sender details, message and any attachments you add. "
        "Email and support providers process this correspondence to deliver and manage your request. "
        "Deleting Awdah does not delete messages you already sent."
    ),
}

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--set', dest='address', help='Monitored email address approved for public use')
args = parser.parse_args()
current = plistlib.loads(plist.read_bytes())['AwdahSupportEmail']
address = args.address if args.address is not None else current
if address or args.address is not None:
    if not re.fullmatch(r'[A-Za-z0-9_+-]+(?:\.[A-Za-z0-9_+-]+)*@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}', address):
        parser.error('Enter one mailbox address without a display name.')
else:
    print('Public email is unset. Contact support stays hidden until a monitored address is configured.')

changes = {}
for name, template in pages.items():
    page = root / name
    body = page.read_text()
    expected = marker + ('\n\n' + template.format(email=current) if current else '')
    if body.count(marker) != 1 or expected not in body or body.count('mailto:') != int(bool(current)):
        parser.error(f'Check the support address and contact text in {name}.')
    if args.address:
        changes[page] = body.replace(expected, marker + '\n\n' + template.format(email=address))

if args.address:
    key = '<key>AwdahSupportEmail</key>\n\t<string>'
    data = plist.read_text()
    if data.count(key + current + '</string>') != 1:
        parser.error('Check the support address in App/Info.plist.')
    changes[plist] = data.replace(key + current + '</string>', key + address + '</string>')
    for path, value in changes.items():
        path.write_text(value)
if address:
    print('Public support address matches the app, help page and privacy policy.')
