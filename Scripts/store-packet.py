"""Assemble local, copyable App Store Connect fields and verified PNGs."""
from html import escape
from pathlib import Path
import shutil
import subprocess
import sys
from zipfile import ZipFile, ZIP_DEFLATED

repo = Path(__file__).resolve().parents[1]
store = repo / "AppStore"
shots = store / "screenshots"
subprocess.run([sys.executable, str(repo / "Scripts/check-screenshots.py"), str(shots)], check=True)
out = repo / "build" / "AppStore"
out.mkdir(parents=True, exist_ok=True)
fields = [
    ("Name", "name"),
    ("Subtitle", "subtitle"),
    ("Promotional text", "promotional_text"),
    ("Description", "description"),
    ("Keywords", "keywords"),
    ("What’s New in This Version", "whats_new"),
]
items = [(label, (store / "en-US" / f"{key}.txt").read_text().strip()) for label, key in fields]
items += [
    ("Support URL", "https://github.com/Dahuum/waqt/blob/main/SUPPORT.md"),
    ("Privacy policy URL", "https://github.com/Dahuum/waqt/blob/main/PRIVACY.md"),
    ("Notes for App Review", (store / "review-notes.txt").read_text().strip()),
]

def field(label, value):
    return f"""<section><div><h3>{escape(label)}</h3>
    <button aria-label="Copy {escape(label)}" type="button">Copy</button></div>
    <p dir="auto">{escape(value)}</p></section>"""

def gallery(device):
    links = []
    order = ["Reader", "Compare", "Today", "Live", "Library", "Map", "Letters", "Widgets", "LockWidgets"]
    for image in sorted(shots.glob(f"{device}-*.png"), key=lambda i: order.index(i.stem.split("-")[-1])):
        name = escape(image.name, quote=True)
        label = escape(image.stem.split("-")[-1].replace("LockWidgets", "Lock Screen widgets"))
        links.append(f'<a href="screenshots/{name}" download><img src="screenshots/{name}" alt="{label}"><span>{label}</span></a>')
    return f'<h3>{device}</h3><div class="gallery">{"".join(links)}</div>'

header = """<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Awdah · App Store Connect</title>
<style>
*{box-sizing:border-box}body{max-width:960px;margin:auto;padding:44px 5% 96px;font:16px/1.5 system-ui;color:#133536;background:#f6f8f6}
header,section div{display:flex;align-items:center;justify-content:space-between;gap:16px}
header{justify-content:start}header img{width:76px;border-radius:22%}h1{font-size:36px;letter-spacing:-1px;margin:0;line-height:1.15}
header p{margin:4px 0 0;color:#466563}h2{font-size:24px;letter-spacing:-.5px;margin:40px 0 8px}
a{color:#006c63}section{margin:12px 0;background:#fff;border:1px solid #dbe5e3;border-radius:16px;padding:16px 22px}
section h3{font-size:16px;margin:0;color:#065855}section p{margin:10px 0 0;white-space:pre-wrap;overflow-wrap:anywhere}
button{cursor:pointer;border:0;background:#e0f2ec;color:#025851;padding:9px 18px;font-size:14px;border-radius:24px;font-weight:600}
button:hover{background:#bce8de}.gallery{display:grid;grid-template-columns:repeat(5,1fr);gap:12px}
.gallery a{font-size:14px;text-align:center}.gallery img{display:block;width:100%;border:1px solid #dbe5e3;border-radius:9px;margin-bottom:6px}
@media(max-width:600px){.gallery{grid-template-columns:repeat(2,1fr)}body{padding-top:24px}}
</style>
<header><img src="Awdah.png" alt=""><div><h1>Awdah</h1><p>English (U.S.) · العربية · Free · iPhone and iPad</p></div></header>
<p>Open <a href="https://appstoreconnect.apple.com/apps">App Store Connect</a> and select the iOS app with bundle ID <strong>com.dahuum.salatwidget</strong>. Use your own account for signing and submission.</p>
<h2>Store listing</h2>"""
footer = """<script>
document.querySelectorAll('button').forEach(button=>button.addEventListener('click',async()=>{
  const field=button.closest('section').querySelector('p');
  try {await navigator.clipboard.writeText(field.textContent);button.textContent='Copied'}
  catch {const range=document.createRange();range.selectNodeContents(field);const selected=window.getSelection();selected.removeAllRanges();selected.addRange(range);button.textContent='Press ⌘C'}
  setTimeout(()=>button.textContent='Copy',2400)
}))
</script></html>"""
html = header + "<h3>English (U.S.)</h3>" + "".join(field(*item) for item in items[:len(fields)])
html += '<h3 lang="ar" dir="rtl">العربية</h3>'
html += "".join(field(label, (store / "ar-SA" / f"{key}.txt").read_text().strip()) for label, key in fields)
html += "<h2>App Review</h2>" + "".join(field(*item) for item in items[len(fields):])
html += '<h2>Screenshots</h2><p>Choose a capture to download it, or drag the PNGs from the screenshots folder into the matching device section.</p>'
html += gallery("iPhone") + gallery("iPad")
arabic = sorted((store / "ar-SA/screenshots").glob("*.png"))
html += '<h3 lang="ar" dir="rtl">معرض الأدوات على iPhone</h3><div class="gallery">'
for image in arabic:
    url = "ar-SA/" + escape(image.name, quote=True)
    html += f'<a href="{url}" download><img src="{url}" alt="{escape(image.stem)}"></a>'
html += "</div>" + footer

icon = repo / "Resources/Assets.xcassets/AppIcon.appiconset/Awdah.png"
(out / "index.html").write_text(html)
shutil.copyfile(icon, out / icon.name)
(out / "screenshots").mkdir(exist_ok=True)
files = [out / "index.html", out / icon.name]
(out / "ar-SA").mkdir(exist_ok=True)
for image in arabic:
    files.append(Path(shutil.copy(image, out / "ar-SA")))
for image in sorted(shots.glob("*.png")):
    files.append(Path(shutil.copy(image, out / "screenshots")))
with ZipFile(out.parent / "Awdah-AppStore.zip", "w", compression=ZIP_DEFLATED) as packet:
    for file in files:
        packet.write(file, file.relative_to(out.parent))
print(f"Listing and screenshots ready at {out / 'index.html'}")
