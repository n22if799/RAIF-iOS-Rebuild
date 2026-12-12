#!/usr/bin/env python3
from pathlib import Path
import hashlib, json, plistlib, re, subprocess
ROOT=Path("extracted/CINEMAX.app")
OUT=Path("analysis-output")
OUT.mkdir(exist_ok=True)
def sha256(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1048576),b""): h.update(b)
 return h.hexdigest()
def run(args):
 try: return subprocess.run(args,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120).stdout
 except Exception as e: return "[unavailable: %s]"%e
if not ROOT.is_dir(): raise SystemExit("Missing extracted app bundle")
files=sorted(p for p in ROOT.rglob("*") if p.is_file())
rows=[{"path":str(p.relative_to(ROOT)),"bytes":p.stat().st_size,"sha256":sha256(p)} for p in files]
(OUT/"file-inventory.json").write_text(json.dumps(rows,indent=2),encoding="utf-8")
lines=["# Extracted iOS App — Static Analysis","","Files inventoried: %d"%len(files),""]
try:
 info=plistlib.loads((ROOT/"Info.plist").read_bytes())
 for k in ("CFBundleIdentifier","CFBundleName","CFBundleDisplayName","CFBundleShortVersionString","CFBundleVersion","MinimumOSVersion","UIDeviceFamily","LSApplicationQueriesSchemes","UIBackgroundModes"):
  if k in info: lines.append("- %s: %s"%(k,json.dumps(info[k],ensure_ascii=False)))
 (OUT/"Info.plist.json").write_text(json.dumps(info,indent=2,ensure_ascii=False,default=str),encoding="utf-8")
except Exception as e: lines.append("Info.plist parse failed: %s"%e)
lines += ["","## Largest files",""]
for x in sorted(rows,key=lambda x:x["bytes"],reverse=True)[:40]: lines.append("- %s — %s bytes"%(x["path"],format(x["bytes"],",")))
frameworks=sorted(p.name for p in (ROOT/"Frameworks").glob("*.framework")) if (ROOT/"Frameworks").exists() else []
lines += ["","## Embedded frameworks",""]+["- "+x for x in frameworks]
lines += ["","## JavaScript and configuration assets",""]
for p in files:
 if p.suffix.lower() in {".js",".mjs",".json",".map"}:
  lines.append("- %s — %s bytes"%(p.relative_to(ROOT),p.stat().st_size))
  if p.suffix.lower() in {".js",".mjs"}:
   d=p.read_text(encoding="utf-8",errors="replace")
   if "sourceMappingURL=" in d: lines.append("  - Source map reference present")
   if re.search(r"\b(function|class|const|let|var)\s+\w+",d): lines.append("  - Readable JavaScript code detected")
exe=ROOT/"CINEMAX"
if exe.exists():
 lines += ["","## Executable metadata","", "file output:",run(["file",str(exe)]),"Linked libraries:",run(["otool","-L",str(exe)])[:12000],"Exported symbols:",run(["nm","-gU",str(exe)])[:30000]]
 ss=run(["strings","-a",str(exe)])
 hits=[s for s in ss.splitlines() if len(s)<=160 and re.search(r"(SwiftUI|UIKit|Kotlin|Compose|mpv|Stremio|torrent|Player|Stream|Addon|Manifest|AVPlayer|ViewController)",s,re.I)]
 lines += ["","## Selected executable clues",""]+list(dict.fromkeys(hits[:500]))
(OUT/"STATIC-ANALYSIS.md").write_text("\n".join(lines)+"\n",encoding="utf-8")
print("Analyzed %d files"%len(files))
